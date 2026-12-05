# =====================================================================================================================
#                                          TRAVEL AGENCY BOOKING SYSTEM
# =====================================================================================================================
#  What this program does
#    1. Book Travel   : takes customer details, 
#                       trip details (date, destination, vehicle, seats, hotel, rooms),
#                       shows a summary, saves the booking and prints a receipt / voucher.
#    2. View Booking  : finds an old booking by its Booking ID.
#
#  Files
#    hotels.csv    (input)  : destinations, hotels, rooms and seats
#    bookings.csv  (output) : one line for every booking
#    vouchers/     (output) : <BookingID>.txt, a printable voucher
#
#  Business rules
#    - Seats left  = total seats of the destination - seats already booked
#    - Rooms left  = rooms of the hotel             - rooms already booked
#    - 7 or more seats = 10% discount on the transport cost only
#    - Total price = room cost + transport cost - discount
#
#  Program flow
#    Main menu -> Customer details -> Trip details -> Confirmation -> Save booking -> Receipt -> (optional) voucher
# =====================================================================================================================

# ---------------- 1. Settings ----------------

# All fixed values are kept here, so prices can be changed in one place.
HOTEL_FILE="hotels.csv"
BOOKING_FILE="bookings.csv"
VOUCHER_DIR="vouchers"

# Arrays: index 0, 1, 2 always belong together.
#   Bus = 500, Train = 800, Plane = 3000      
#   Single = 2000, Double = 3500, Family = 5000
VEHICLES=(Bus Train Plane)
SEAT_PRICE=(500 800 3000)            # BDT per seat
ROOM_TYPES=(Single Double Family)
ROOM_PRICE=(2000 3500 5000)          # BDT per room
# Rule: 7 or more seats = 10% off the transport cost

LINE="============================================================"     # used for headings

# Start-up check: the program cannot work without hotels.csv.
if [ ! -f "$HOTEL_FILE" ]; then
    echo "Error: $HOTEL_FILE not found. Run this script from its own folder."
    exit 1
fi

# Make a clean temporary copy of hotels.csv.
#   tr -d '\r'  : removes Windows line endings
#   tr '\t' ',' : turns tabs into commas
HOTELS=$(mktemp)
tr -d '\r' < "$HOTEL_FILE" | tr '\t' ',' > "$HOTELS"
trap 'rm -f "$HOTELS"' EXIT                             # delete the temporary file when the program ends

# If bookings.csv is missing or empty, create it with a header line.
[ -s "$BOOKING_FILE" ] || echo "BookingID,TravelDate,Name,Mobile,Email,Address,Destination,Vehicle,Seats,Hotel,Rooms,TotalPrice,BookedOn" > "$BOOKING_FILE"

# ---------------- 2. Screen and input helpers ----------------

# Small functions that are used again and again by the rest of the program.

# center "text" width  ->  prints the text in the middle of that width
center() { printf '%*s\n' $(( ($2 + ${#1}) / 2 )) "$1"; }

# title "TEXT"  ->  heading with a line above and below
title()  { echo; echo "$LINE"; center "$1" 60; echo "$LINE"; }

error() { echo "  $1"; }                                # error message
ok()    { echo "  $1"; }                                # normal / success message

# bd_date [date options]  ->  the date command, always in Bangladesh time (UTC+6)
#   Used for today's date, the 2-year limit and the booking time.
bd_date() { TZ=BDT-6 date "$@"; }

# ask "Question" "default"
#   Shows the question, reads the user's answer and stores it in ANSWER.
#   If the user only presses ENTER, the default value is used.
ask() {
    read -r -p "  $1${2:+ [$2]}: " ANSWER || exit 0     # exit quietly if the input is closed
    ANSWER=$(sed 's/^ *//; s/ *$//' <<< "$ANSWER")      # remove spaces at both ends
    ANSWER=${ANSWER:-$2}                                # empty answer -> default
}

# ask_required "Question" "default"
#   Like ask, but keeps asking until the answer is not empty.
ask_required() {
    while true; do
        ask "$1" "$2"
        [ -n "$ANSWER" ] && return
        error "$1 cannot be empty !!!"
    done
}

# ask_number "Question" min max ["default"]
#   Keeps asking until the user enters a whole number between min and max.
ask_number() {
    while true; do
        ask "$1" "$4"
        # Is it only digits, and inside the allowed range?
        if [[ "$ANSWER" =~ ^[0-9]{1,9}$ ]] && (( 10#$ANSWER >= $2 && 10#$ANSWER <= $3 )); then
            ANSWER=$((10#$ANSWER)); return              # 10# means "decimal", so 007 becomes 7
        fi
        error "Invalid number !!! Please enter a number from $2 to $3."
    done
}

# ask_yes_no "Question"  ->  success (0) for y, failure (1) for n
ask_yes_no() {
    while true; do
        ask "$1 (y/n)"
        case "$ANSWER" in [Yy]) return 0 ;; [Nn]) return 1 ;; esac
        error "Invalid input !!! Please enter y or n."
    done
}

# menu "Heading" item1 item2 ...
#   Shows a numbered list. The chosen number goes to ANSWER and the chosen text to PICKED.
menu() {
    local heading="$1" i; shift                         # shift removes the heading, only the items are left
    local items=("$@")
    echo; echo "$heading"
    for i in "${!items[@]}"; do echo "   $((i + 1)). ${items[i]}"; done
    echo
    ask_number "Enter your choice" 1 "${#items[@]}"
    PICKED="${items[ANSWER - 1]}"
}

# ---------------- 3. Validation ----------------

# Functions that check whether the user's input is correct.

# clean_mobile  ->  keeps digits only and removes 880 or 0 from the start
#   +8801712345678  ->  1712345678        01712345678  ->  1712345678
clean_mobile() {
    local d="${1//[^0-9]/}"                             # delete everything that is not a digit
    d=${d#880}                                          # remove 880 from the start (if present)
    echo "${d#0}"                                       # remove 0 from the start (if present)
}

# check_date  ->  the date must be:
#   - in the format dd-mm-yyyy        - a real date (no 31-02-2027)
#   - today or in the future          - not more than 2 years ahead
# If something is wrong it prints the reason and returns 1.
check_date() {
    local d="$1" day month year today limit chosen
    if [[ ! "$d" =~ ^([0-9]{2})-([0-9]{2})-([0-9]{4})$ ]]; then
        echo "Invalid date format !!! Please use the format dd-mm-yyyy."; return 1
    fi
    day=${BASH_REMATCH[1]}; month=${BASH_REMATCH[2]}; year=${BASH_REMATCH[3]}

    # Ask the system's date command to rebuild the date. A fake date like 31-02 comes back different.
    if [ "$(date -d "$year-$month-$day" +%d-%m-%Y 2>/dev/null)" != "$d" ]; then
        echo "This date does not exist !!!"; return 1
    fi

    # Compare as yyyymmdd numbers, using Bangladesh time (UTC+6).
    chosen="$year$month$day"
    today=$(bd_date +%Y%m%d)
    limit=$(bd_date -d "+2 years" +%Y%m%d)
    if (( chosen < today )); then echo "Past dates are not allowed !!!"; return 1; fi
    if (( chosen > limit )); then echo "Date cannot be more than 2 years ahead !!!"; return 1; fi
    return 0
}

# ---------------- 4. Booking data and price ----------------

# One booking is stored in the variables b_id, b_name, b_date, ... (b_ = booking).
#   b_v   = vehicle number (0 Bus, 1 Train, 2 Plane)
#   ROOMS = how many Single, Double and Family rooms, for example (1 2 0)

# Clears all booking variables before a new booking starts.
new_booking() {
    b_id="";  b_name="";  b_mobile="";  b_email="";  b_address=""
    b_date="";  b_dest="";  b_hotel="";  b_created=""
    b_v=0;  b_seats=0;  b_total=0
    ROOMS=(0 0 0)
}

# transport cost = number of seats x price of one seat
transport_cost() { echo $(( b_seats * ${SEAT_PRICE[b_v]} )); }

# discount = 10% of the transport cost, only for 7 or more seats
discount() {
    if (( b_seats >= 7 )); then echo $(( $(transport_cost) / 10 )); else echo 0; fi
}

# room cost = sum of (rooms x price) for Single, Double and Family
room_cost() {
    local i sum=0
    for i in 0 1 2; do sum=$(( sum + ROOMS[i] * ROOM_PRICE[i] )); done
    echo $sum
}

# total price = room cost + transport cost - discount
calc_total() { echo $(( $(room_cost) + $(transport_cost) - $(discount) )); }

# rooms_text ", "  ->  "Single x 2, Double x 1"   (the separator is given by the caller)
rooms_text() {
    local i text=""
    for i in 0 1 2; do
        if (( ROOMS[i] > 0 )); then text="${text:+$text$1}${ROOM_TYPES[i]} x ${ROOMS[i]}"; fi
    done
    echo "${text:-none}"                                # "none" if no room is chosen
}

# ---------------- 5. Availability ----------------

# seats left = seats of the destination - seats already booked on that date
# rooms left = rooms of the hotel       - rooms already booked on that date
# (never below 0)

# Both functions use awk, which reads two files one after another:
#   1st file = hotels.csv    (how many seats / rooms exist)
#   2nd file = bookings.csv  (how many are already booked on that date)

# hotels.csv columns  : 1 Destination, 2 Hotel, 3-5 Single/Double/Family rooms, 6-8 Bus/Train/Plane seats
# bookings.csv columns: 2 TravelDate, 7 Destination, 8 Vehicle, 9 Seats, 10 Hotel, 11 Rooms ("Single x 2;Double x 1")

seats_left() {                       # seats_left date destination vehicle_number
    awk -F, -v date="$1" -v dest="$2" -v vehicle="${VEHICLES[$3]}" -v col=$(($3 + 6)) '
        # file 1: add the seats of every hotel in this destination
        FNR == NR { if (FNR > 1 && $1 == dest) total += $col; next }
        # file 2: subtract seats already booked (same date, destination and vehicle)
        FNR > 1 && $2 == date && $7 == dest && $8 == vehicle { total -= $9 }
        END { print (total > 0 ? total : 0) }' "$HOTELS" "$BOOKING_FILE"
}

rooms_left() {                       # rooms_left date destination hotel room_number
    awk -F, -v date="$1" -v dest="$2" -v hotel="$3" -v room="${ROOM_TYPES[$4]}" -v col=$(($4 + 3)) '
        # file 1: rooms of this room type in this hotel
        FNR == NR { if (FNR > 1 && $1 == dest && $2 == hotel) total = $col; next }
        # file 2: subtract rooms already booked (same date, destination and hotel)
        FNR > 1 && $2 == date && $7 == dest && $10 == hotel {
            n = split($11, parts, ";")                  # "Single x 2;Double x 1" -> two parts
            for (i = 1; i <= n; i++) { split(parts[i], w, " "); if (w[1] == room) total -= w[3] }
        }
        END { print (total > 0 ? total : 0) }' "$HOTELS" "$BOOKING_FILE"
}

# ---------------- 6. Receipt, voucher, save, find ----------------

# Prints the receipt. It is plain text on purpose, so the same output
# can be shown on screen and also saved as a voucher file.
show_receipt() {
    local i
    echo
    echo "================================================"
    center "TRAVEL AGENCY  -  Booking Confirmation" 46
    center "BOOKING ID : $b_id" 46
    echo "================================================"
    echo "  Name        : $b_name"
    echo "  Mobile      : $b_mobile"
    echo "  Email       : $b_email"
    echo "  Address     : $b_address"
    echo "------------------------------------------------"
    echo "  Travel date : $b_date"
    echo "  Destination : $b_dest"
    echo "  Vehicle     : ${VEHICLES[b_v]} ($b_seats seats)"
    echo "  Hotel       : $b_hotel"
    echo "  Rooms       : $(rooms_text ', ')"
    echo "------------------------------------------------"
    # printf '%-32s %8s' = text on the left (32 wide), amount on the right (8 wide)
    printf '  %-32s %8s BDT\n' "${VEHICLES[b_v]} x $b_seats @ ${SEAT_PRICE[b_v]}" "$(transport_cost)"
    if (( $(discount) > 0 )); then
        printf '  %-32s %8s BDT\n' "Transport discount (10%)" "- $(discount)"
    fi
    for i in 0 1 2; do
        if (( ROOMS[i] > 0 )); then                     # show only the room types that were booked
            printf '  %-32s %8s BDT\n' "${ROOM_TYPES[i]} room x ${ROOMS[i]} @ ${ROOM_PRICE[i]}" "$(( ROOMS[i] * ROOM_PRICE[i] ))"
        fi
    done
    echo "------------------------------------------------"
    printf '  %-32s %8s BDT\n' "TOTAL" "$b_total"
    echo "================================================"
    echo "  Booked on $b_created"
    echo "  Please show your Booking ID at check-in."
    echo "================================================"
}

# Saves the receipt as vouchers/<BookingID>.txt and sends it to a printer if one is available.
print_voucher() {
    mkdir -p "$VOUCHER_DIR"                             # create the folder if it does not exist
    show_receipt > "$VOUCHER_DIR/$b_id.txt"             # > writes the receipt into a file
    ok "Voucher saved: $VOUCHER_DIR/$b_id.txt"
    command -v lp > /dev/null 2>&1 && lp "$VOUCHER_DIR/$b_id.txt" > /dev/null 2>&1 && ok "Sent to the printer."
}

# offer_voucher  ->  asks "Print booking details?" and prints the voucher if the answer is yes.
#   Used after a new booking and also after viewing an old booking.
offer_voucher() { ask_yes_no "Print booking details?" && print_voucher; }

# load_booking ID  ->  finds the booking in bookings.csv and fills the b_* variables and ROOMS.
# Returns 1 if the ID does not exist.
load_booking() {
    local line vehicle rooms i pattern
    line=$(awk -F, -v id="$1" 'NR > 1 && $1 == id {print; exit}' "$BOOKING_FILE")    # find the line with this ID
    [ -n "$line" ] || return 1
    new_booking
    # Split the CSV line into the 13 columns.
    IFS=, read -r b_id b_date b_name b_mobile b_email b_address b_dest vehicle b_seats b_hotel rooms b_total b_created <<< "$line"
    b_address=${b_address//;/,}                         # in the file the address has ; instead of , so change it back
    for i in 0 1 2; do
        [ "${VEHICLES[i]}" = "$vehicle" ] && b_v=$i     # vehicle name -> vehicle number
        pattern="${ROOM_TYPES[i]} x ([0-9]+)"           # example: "Single x 2"
        [[ "$rooms" =~ $pattern ]] && ROOMS[i]=${BASH_REMATCH[1]}
    done
    return 0
}

# random_id  ->  prints a random Booking ID: BK + a number from 10000 to 99999
random_id() { echo "BK$(( RANDOM % 90000 + 10000 ))"; }

# save_booking
#   1. checks again that seats and rooms are still free (someone may have booked meanwhile)
#   2. creates a unique Booking ID (BK + 5 digits)
#   3. adds one line to bookings.csv
# If seats or rooms are gone, FLASH gets the reason and 1 is returned.
save_booking() {
    local i
    if (( b_seats > $(seats_left "$b_date" "$b_dest" "$b_v") )); then
        FLASH="Sorry !!! The seats were just taken by another booking. Please choose again."
        return 1
    fi
    for i in 0 1 2; do
        if (( ROOMS[i] > $(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i") )); then
            FLASH="Sorry !!! The rooms were just taken by another booking. Please choose again."
            return 1
        fi
    done

    b_id=$(random_id)
    while grep -q "^$b_id," "$BOOKING_FILE"; do         # make sure the ID is new
        b_id=$(random_id)
    done
    b_total=$(calc_total)
    b_created=$(bd_date '+%d-%m-%Y %I:%M %p')           # booking time in Bangladesh time
    # >> adds the line at the end of the file
    # In the file, commas of the address are saved as ; (a comma would start a new column)
    echo "$b_id,$b_date,$b_name,$b_mobile,$b_email,${b_address//,/;},$b_dest,${VEHICLES[b_v]},$b_seats,$b_hotel,$(rooms_text ';'),$b_total,$b_created" >> "$BOOKING_FILE"
}

# ---------------- 7. Book Travel ----------------

# Step 1: customer details. Every field is asked again until it is valid.
# If a value already exists (when editing), it is shown as the default.
customer_step() {
    local digits
    echo; echo "--- Customer Details ---"; echo

    # Name must not be empty
    ask_required "Full name" "$b_name"
    b_name=${ANSWER//,/ }                               # a comma would break the CSV file

    # Mobile: clean it first, then check the Bangladesh format
    #   1 + [3-9] + 8 digits = 10 digits, so the full number is 01XXXXXXXXX
    while true; do
        ask "Mobile number" "${b_mobile:1}"
        digits=$(clean_mobile "$ANSWER")
        [[ "$digits" =~ ^1[3-9][0-9]{8}$ ]] && break
        error "Invalid mobile number !!! Example: 01712345678 (operator code 013 - 019)."
    done
    b_mobile="0$digits"

    # Email: small letters and numbers only, must end with @gmail.com
    while true; do
        ask "Email (example: name123@gmail.com)" "$b_email"
        ANSWER=${ANSWER,,}                              # make it lower case
        [[ "$ANSWER" =~ ^[a-z0-9]+@gmail\.com$ ]] && break
        error "Invalid email !!! Use small letters and numbers, ending with @gmail.com."
    done
    b_email="$ANSWER"

    # Address must not be empty
    ask_required "Address" "$b_address"
    b_address=$ANSWER                                   # commas are kept here, they change to ; only when saved to the file
}

# Asks for the travel date. ENTER = today. Accepts 25-12-2027, 25/12/2027 or 25.12.2027.
get_date() {
    local message
    while true; do
        ask "Travel date (press ENTER for today, or type another date in dd-mm-yyyy)" ""
        [ -z "$ANSWER" ] && ANSWER=$(bd_date +%d-%m-%Y)
        ANSWER=${ANSWER//[\/. ]/-}                      # change / . and space into -
        if message=$(check_date "$ANSWER"); then break; fi
        error "$message"
    done
    b_date="$ANSWER"
}

# Shows every destination from hotels.csv once (no repeats) and lets the user pick one.
get_destination() {
    local list
    # tail skips the header, cut takes column 1, awk removes duplicates, mapfile puts the lines in an array
    mapfile -t list < <(tail -n +2 "$HOTELS" | cut -d, -f1 | awk 'NF && !seen[$0]++')
    menu "Select destination" "${list[@]}"
    b_dest="$PICKED"
}

# Vehicle and number of seats. Returns 1 if every vehicle is sold out on that date.
get_vehicle() {
    local i msg left seats=()
    for i in 0 1 2; do seats[i]=$(seats_left "$b_date" "$b_dest" "$i"); done    # seats left for Bus, Train, Plane
    if (( seats[0] + seats[1] + seats[2] == 0 )); then
        error "No seats available on $b_date !!! Please choose another date or destination."
        return 1
    fi

    # A sold-out vehicle cannot be chosen
    while true; do
        echo; echo "Select vehicle"
        for i in 0 1 2; do
            msg="${seats[i]} seats left"; (( seats[i] == 0 )) && msg="Sold out"
            printf '   %s. %-6s %5s BDT / seat   %s\n' "$((i + 1))" "${VEHICLES[i]}" "${SEAT_PRICE[i]}" "$msg"
        done
        echo
        ask_number "Enter your choice" 1 3
        b_v=$((ANSWER - 1))                             # menu number 1,2,3 -> index 0,1,2
        (( seats[b_v] > 0 )) && break
        error "${VEHICLES[b_v]} is sold out !!! Please choose another vehicle."
    done

    # Number of seats: at least 1, at most what is left
    left=${seats[b_v]}
    echo "  Offer: book 7 or more seats and get 10% off the transport cost."
    ask_number "Number of seats (maximum: $left)" 1 "$left"
    b_seats=$ANSWER
    if (( b_seats >= 7 )); then ok "You get a 10% discount on transport!"; fi
}

# Hotel of the chosen destination. A hotel with no rooms left cannot be chosen.
get_hotel() {
    local i total list
    while true; do
        # hotels of this destination only
        mapfile -t list < <(awk -F, -v dest="$b_dest" 'NR > 1 && $1 == dest {print $2}' "$HOTELS")
        menu "Select hotel" "${list[@]}"
        b_hotel="$PICKED"
        total=0
        for i in 0 1 2; do total=$(( total + $(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i") )); done
        (( total > 0 )) && return                       # at least one room is free: OK
        error "$b_hotel has no rooms left on $b_date !!! Please choose another hotel."
    done
}

# Rooms: choose a room type -> enter how many -> add or change another type, or finish.
# An already chosen type can be changed to a new number; 0 removes it.
get_rooms() {
    local i left msg
    ROOMS=(0 0 0)                                       # start with no rooms
    while true; do
        echo; echo "Select room type"
        for i in 0 1 2; do
            left=$(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i")
            msg="$left available"
            (( left == 0 )) && msg="none available"
            (( ROOMS[i] > 0 )) && msg="$left available   (you chose ${ROOMS[i]})"
            printf '   %s. %-7s %5s BDT / room   %s\n' "$((i + 1))" "${ROOM_TYPES[i]}" "${ROOM_PRICE[i]}" "$msg"
        done
        echo
        ask_number "Enter your choice" 1 3
        i=$((ANSWER - 1))
        left=$(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i")
        if (( left == 0 )); then error "None available !!! Please choose another type."; continue; fi

        if (( ROOMS[i] > 0 )); then                     # already chosen: change the number (0 = remove it)
            echo "  You already chose ${ROOMS[i]} ${ROOM_TYPES[i]} room(s). Type the new total number."
            ask_number "New number of ${ROOM_TYPES[i]} rooms (maximum: $left, 0 = remove)" 0 "$left"
        else                                            # new type: at least 1 room
            ask_number "Number of ${ROOM_TYPES[i]} rooms (maximum: $left)" 1 "$left"
        fi
        ROOMS[i]=$ANSWER

        echo
        if (( ROOMS[0] + ROOMS[1] + ROOMS[2] == 0 )); then
            error "No room selected !!! Please book at least one room."      # at least one room is compulsory
        elif ! ask_yes_no "Add or change another room type?"; then
            return
        fi
    done
}

# Step 2: trip details = date -> destination -> vehicle and seats -> hotel -> rooms.
trip_step() {
    echo; echo "--- Trip Details ---"; echo
    while true; do                                      # no seats? start again from the date
        get_date
        get_destination
        get_vehicle && break
    done
    get_hotel
    get_rooms
}

# Step 3: shows everything the user entered, with the final price, before saving.
show_confirmation() {
    title "CONFIRM YOUR BOOKING"
    echo
    if (( $(discount) > 0 )); then ok "You got a 10% discount on transport!"; echo; fi
    echo "   Name           : $b_name"
    echo "   Mobile         : $b_mobile"
    echo "   Email          : $b_email"
    echo "   Address        : $b_address"
    echo
    echo "   Travel date    : $b_date"
    echo "   Destination    : $b_dest"
    echo "   Vehicle        : ${VEHICLES[b_v]} ($b_seats seats)"
    echo "   Hotel          : $b_hotel"
    echo "   Rooms          : $(rooms_text ', ')"
    echo
    echo "   Transport cost : $(( $(transport_cost) - $(discount) )) BDT"      # transport after discount
    echo "   Room cost      : $(room_cost) BDT"
    echo "   TOTAL PRICE    : $(calc_total) BDT"
    echo
    echo "   [Y] Confirm booking"
    echo "   [C] Edit customer details"
    echo "   [T] Edit trip details"
    echo "   [N] Cancel booking"
    echo
}

# The whole booking process: customer -> trip -> confirmation -> save -> receipt.
book_travel() {
    new_booking
    title "NEW BOOKING"
    customer_step
    trip_step

    # Confirmation loop: stays here until the booking is saved or cancelled.
    while true; do
        show_confirmation
        while true; do
            ask "Your choice" ""
            [[ "$ANSWER" =~ ^[YyCcTtNn]$ ]] && break
            error "Invalid choice !!! Please enter Y, C, T or N."
        done
        case "$ANSWER" in
            [Cc]) customer_step ;;                      # edit customer, then show the summary again
            [Tt]) trip_step ;;                          # edit trip, then show the summary again
            [Nn]) echo; echo "  Booking cancelled."; return ;;
            [Yy]) if save_booking; then break; fi       # saved: leave the loop
                  error "$FLASH"; trip_step ;;          # seats/rooms gone: choose the trip again
        esac
    done

    # Step 4: success message, receipt and optional voucher
    title "BOOKING SUCCESSFUL"
    ok "Your Booking ID is: $b_id"
    show_receipt
    echo
    offer_voucher
}

# ---------------- 8. View Booking and Main Menu ----------------

# Finds an old booking by its ID and shows the receipt again.
view_booking() {
    title "VIEW BOOKING"
    while true; do
        ask "Enter Booking ID (example: BK12345)" ""
        if ! load_booking "${ANSWER^^}"; then           # ${ANSWER^^} = capital letters, so bk12345 also works
            error "Booking ID not found !!!"
            return
        fi
        show_receipt
        echo
        offer_voucher
        ask_yes_no "Search another booking?" || return
    done
}

# ---------------- Program starts here ----------------
# Welcome banner (shown only once)
echo ""; echo "$LINE"
center "TRAVEL AGENCY BOOKING SYSTEM" 60
center "Plan your trip. Book in minutes." 60
echo "$LINE"

# Main menu: repeats until the user chooses Exit
while true; do
    title "MAIN MENU"
    echo "   1. Book Travel"
    echo "   2. View Booking by ID"
    echo "   3. Exit"
    echo
    ask_number "Enter your choice" 1 3             # a wrong input shows the error right here
    case "$ANSWER" in
        1) book_travel ;;
        2) view_booking ;;
        3) echo; echo "  Thank you for using Travel Agency. Goodbye!"; echo; exit 0 ;;
    esac
done