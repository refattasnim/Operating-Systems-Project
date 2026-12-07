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

# Bash Symbols and commands used in this program:
#     $1, $2, $3   = the first, second, third value given to a function.      $@  = all the values given.
#     ${#x}        = length of x (number of characters / items).              $(command) = runs the command and takes its output.
#     $(( ))       = arithmetic (add, subtract, multiply, divide).            (( ))      = numeric comparison / condition.
#     [ ] and [[ ]] = condition checks (file exists, empty, regex matches).
#     &&           = run the next part only if the previous one succeeded.   ||         = run the next part only if the previous one failed.
#     |            = pipe: the output of one command becomes the input of the next.
#     >            = write output into a file (replaces old content).        >>         = append to the end of a file.
#     <            = take input from a file.                                  <<<        = give a string as input.
#     ${x:-d}      = use d if x is empty (default).                           ${x//a/b}  = replace every a in x with b.
#     ${x#p}       = remove p from the start of x.                            ${x^^} = uppercase.   ${x,,} = lowercase.
#     =~           = regex (pattern) match.                                   local      = variable lives only inside this function.
#     return 0     = success (everything fine).                               return 1   = failure (something went wrong).
#     awk -F,      = tool that reads a text file split into columns by comma. $1, $2 inside awk = 1st, 2nd column of that line.
# =====================================================================================================================

# ---------------- 1. Settings ----------------

# Prothome file er naam gulo variable e rakhchi, jate pore daam / naam bodlate hole shudhu ekhane bodlalei hoy.
# Ei line e input file hotels.csv er naam rakhlam.
HOTEL_FILE="hotels.csv"
# Ei line e booking save korar file bookings.csv er naam rakhlam.
BOOKING_FILE="bookings.csv"
# Ei line e voucher save korar folder er naam (vouchers) rakhlam.
VOUCHER_DIR="vouchers"

# Array mane ekta variable e onek value. Index 0 theke shuru hoy.
# Ei array te 3 ta gari er naam rakhlam: Bus (0), Train (1), Plane (2).
VEHICLES=(Bus Train Plane)
# Ei array te oi gari gulor ek seat er dam rakhlam, same serial e: Bus 500, Train 800, Plane 3000.
# Mane index 0 ta Bus er dam, index 1 ta Train er dam. Dui array er index mile jay.
SEAT_PRICE=(500 800 3000)
# Ei array te room er 3 ta type rakhlam: Single (0), Double (1), Family (2).
ROOM_TYPES=(Single Double Family)
# Ei array te room er dam rakhlam, same serial e: Single 2000, Double 3500, Family 5000.
ROOM_PRICE=(2000 3500 5000)

# Heading er jonno 60 ta '=' diye ekta line banalam, pore bar bar use korbo.
LINE="============================================================"

# Ekhane check korchi hotels.csv file ta ache kina. -f mane 'file ache kina', ar ! mane 'na'.
# Mane file jodi na thake tahole...
if [ ! -f "$HOTEL_FILE" ]; then
    # ...error message dekhabo...
    echo "Error: $HOTEL_FILE not found. Run this script from its own folder."
    # ...ar exit 1 diye program bondho kore dibo. 1 mane error hoyeche. File chhara program cholbe na.
    exit 1
fi

# mktemp ekta notun temporary file banay. Tar naam HOTELS variable e rakhlam.
HOTELS=$(mktemp)
# hotels.csv ta poRe clean kore temporary file e lekhchi.
# tr -d '\r' mane Windows er extra CR character muche dei. tr '\t' ',' mane tab ke comma banai, jate column thik moto pawa jay.
# < diye file theke input nichhi, | diye output arek tr e pathachhi, ar > diye shesh e temporary file e lekhchi.
tr -d '\r' < "$HOTEL_FILE" | tr '\t' ',' > "$HOTELS"
# trap mane 'je kono vabe program shesh hole ei command chalao'. Ekhane temporary file ta delete (rm -f) hoye jabe.
trap 'rm -f "$HOTELS"' EXIT

# -s mane 'file ache ar khali na'. Jodi na thake ba khali thake (|| er por) tahole prothom line e column er naam (header) likhe file banai.
# Total 13 ta column: BookingID, TravelDate, Name, Mobile, Email, Address, Destination, Vehicle, Seats, Hotel, Rooms, TotalPrice, BookedOn.
[ -s "$BOOKING_FILE" ] || echo "BookingID,TravelDate,Name,Mobile,Email,Address,Destination,Vehicle,Seats,Hotel,Rooms,TotalPrice,BookedOn" > "$BOOKING_FILE"

# ---------------- 2. Screen and input helpers ----------------

# Ei function text ke line er majhkhane dekhay, heading shundor korar jonno.
# $1 = text, $2 = width. ${#1} = text er length. (width + length) / 2 jaygay daan dike text boshale ta majhkhane ashe.
center() { printf '%*s\n' $(( ($2 + ${#1}) / 2 )) "$1"; }

# Ei function heading dekhay: faka line, upore line, majhkhane text (center), niche abar line.
title()  { echo; echo "$LINE"; center "$1" 60; echo "$LINE"; }

# Ei function error message dekhay. $1 = je message ta dewa hoyeche.
error() { echo "  $1"; }
# Ei function normal ba success message dekhay.
ok()    { echo "  $1"; }

# Ei function Bangladesh er shomoy onujayi date ber kore. TZ=BDT-6 mane UTC+6 timezone. "$@" mane je argument dewa hoyeche shob date command e pathai.
# Ajker date, 2 bochor er limit ar booking er shomoy ekhan theke ashe.
bd_date() { TZ=BDT-6 date "$@"; }

# Ei function user ke proshno kore, uttor niye ANSWER variable e rakhe. Ei function ta pura program e shob jaygay use hoy.
ask() {
    # read user er input nei. -r mane backslash ke normal character dhori, -p mane age proshno dekhai.
    # ${2:+ [$2]} mane default ($2) thakle ' [default]' dekhai, na thakle kichu na. || exit 0 mane input bondho hoye gele chupchap program shesh.
    read -r -p "  $1${2:+ [$2]}: " ANSWER || exit 0
    # sed diye shuru ar shesh er faka space muchhe dei. <<< mane ANSWER er value ta input hishebe dei.
    ANSWER=$(sed 's/^ *//; s/ *$//' <<< "$ANSWER")
    # ${ANSWER:-$2} mane ANSWER khali hole default ($2) boshai. Mane user shudhu ENTER dilei default ta pay.
    ANSWER=${ANSWER:-$2}
}

# Ei function ask er moto, kintu khali uttor nei na. Naam, address er moto jinish e eta use hoy.
ask_required() {
    # while true mane infinite loop. return na howa porjonto loop cholbe.
    while true; do
        # ask diye proshno kori.
        ask "$1" "$2"
        # -n mane 'khali na'. Uttor khali na hole && er por return, mane function theke ber hoye jai.
        [ -n "$ANSWER" ] && return
        # Khali hole error dekhai, loop abar cholbe.
        error "$1 cannot be empty !!!"
    done
}

# Ei function user er kach theke ekta number nei. $1 = proshno, $2 = min, $3 = max, $4 = default (na dilew cholbe).
ask_number() {
    # Shothik number na dewa porjonto loop cholbe.
    while true; do
        # ask diye proshno kori, default hishebe $4 dei.
        ask "$1" "$4"
        # Check kori: ^[0-9]{1,9}$ mane shudhu 1 theke 9 ta digit, && mane ar, ar (( )) te min ($2) o max ($3) er moddhe kina.
        # 10#$ANSWER mane number ta ke decimal dhori, jate 007 ke 7 dhora hoy.
        if [[ "$ANSWER" =~ ^[0-9]{1,9}$ ]] && (( 10#$ANSWER >= $2 && 10#$ANSWER <= $3 )); then
            # Thik hole number ta ANSWER e clean kore rakhi ar return diye function theke ber hoye jai.
            ANSWER=$((10#$ANSWER)); return
        fi
        # Thik na hole error dekhai, loop abar cholbe.
        error "Invalid number !!! Please enter a number from $2 to $3."
    done
}

# Ei function Y/N proshno kore. Y dile return 0 mane yes, N dile return 1 mane no. Tai pore 'if ask_yes_no ...' likha jay.
ask_yes_no() {
    # Y ba N na dewa porjonto loop cholbe.
    while true; do
        # Proshno er shesh e (y/n) jure dei.
        ask "$1 (y/n)"
        # case mane onek condition er moddhe milano. [Yy] mane y ba Y. Y hole return 0, N hole return 1.
        case "$ANSWER" in [Yy]) return 0 ;; [Nn]) return 1 ;; esac
        # Onno kichu dile error dekhai, abar jiggesh korbe.
        error "Invalid input !!! Please enter y or n."
    done
}

# Ei function numbered menu dekhay: 1. 2. 3. ... User number dile ANSWER e number ar PICKED e oi item er naam thake.
menu() {
    # heading = prothom argument. shift diye prothom argument ta shoriye dei, tahole $@ te shudhu item gulo thake.
    local heading="$1" i; shift
    # Baki shob item ke items array te rakhi.
    local items=("$@")
    echo; echo "$heading"
    # ${!items[@]} mane array er shob index (0,1,2...). Loop diye prottek item er pashe (index + 1) number diye dekhai.
    for i in "${!items[@]}"; do echo "   $((i + 1)). ${items[i]}"; done
    echo
    # ${#items[@]} mane item er shonkha. User ke 1 theke oi porjonto choice nite boli.
    ask_number "Enter your choice" 1 "${#items[@]}"
    # User er number theke 1 biyog kore index banai, ar oi item ta PICKED e rakhi.
    PICKED="${items[ANSWER - 1]}"
}

# ---------------- 3. Validation ----------------

# Ei function mobile number ke porishkar kore, jate shob number ek format e thake. Jemon +8801712345678 ba 01712345678 duita-i 1712345678 hobe.
clean_mobile() {
    # ${1//[^0-9]/} mane digit chhara shob kichu (+, -, space) muchhe dei.
    local d="${1//[^0-9]/}"
    # ${d#880} mane shuru te 880 thakle kete dei.
    d=${d#880}
    # ${d#0} mane shuru te 0 thakle kete dei, tarpor echo diye result ferot dei.
    echo "${d#0}"
}

# Ei function date thik kina check kore. Bhul hole karon print kore ar return 1 kore.
check_date() {
    # Ei function er bhitorer variable gulo (local, tai baire er variable er shathe golmal hoy na).
    local d="$1" day month year today limit chosen
    # Regex diye check kori date ta dd-mm-yyyy format e kina (2 digit - 2 digit - 4 digit). () diye din, mash, bochor alada kora.
    if [[ ! "$d" =~ ^([0-9]{2})-([0-9]{2})-([0-9]{4})$ ]]; then
        # Format bhul hole message dekhai ar return 1 kori.
        echo "Invalid date format !!! Please use the format dd-mm-yyyy."; return 1
    fi
    # BASH_REMATCH e () er moddhe dhora value pawa jay. Ekhane din, mash ar bochor alada kore rakhi.
    day=${BASH_REMATCH[1]}; month=${BASH_REMATCH[2]}; year=${BASH_REMATCH[3]}

    # Date ta asholei ache kina check kori. System er date command ke date ta diye abar dd-mm-yyyy te ferot ani.
    # 31-02 er moto fake date hole onno date ferot ashe, tai mile na. 2>/dev/null mane error message lukai.
    if [ "$(date -d "$year-$month-$day" +%d-%m-%Y 2>/dev/null)" != "$d" ]; then
        # Fake date hole message dekhai ar return 1 kori.
        echo "This date does not exist !!!"; return 1
    fi

    # Date ke yyyymmdd number banai (jemon 20271225), jate < > diye tulona kora jay.
    chosen="$year$month$day"
    # Ajker date nei, yyyymmdd format e, Bangladesh time e.
    today=$(bd_date +%Y%m%d)
    # 2 bochor porer date nei, eta shorbocho limit.
    limit=$(bd_date -d "+2 years" +%Y%m%d)
    # Choosen date ajker age hole error (ateet date allowed na).
    if (( chosen < today )); then echo "Past dates are not allowed !!!"; return 1; fi
    # 2 bochor er beshi hole error.
    if (( chosen > limit )); then echo "Date cannot be more than 2 years ahead !!!"; return 1; fi
    # Shob thik, tai return 0 kori mane success.
    return 0
}

# ---------------- 4. Booking data and price ----------------

# Ei function notun booking shuru korar age shob variable khali kore dey. b_ mane booking.
new_booking() {
    # ID, naam, mobile, email, address khali kori.
    b_id="";  b_name="";  b_mobile="";  b_email="";  b_address=""
    # Date, destination, hotel, booking er shomoy khali kori.
    b_date="";  b_dest="";  b_hotel="";  b_created=""
    # b_v (gari er number: 0 Bus, 1 Train, 2 Plane), b_seats (seat shonkha) ar b_total (mot dam) 0 kori.
    b_v=0;  b_seats=0;  b_total=0
    # Room er array ke (0 0 0) kori, mane Single, Double, Family kono room nai.
    ROOMS=(0 0 0)
}

# Transport kharoch = seat shonkha guN ek seat er dam. b_v diye array theke oi gari er dam nei.
transport_cost() { echo $(( b_seats * ${SEAT_PRICE[b_v]} )); }

# Ei function discount ber kore.
discount() {
    # 7 ba beshi seat hole transport kharocher 10% (kharoch / 10), na hole 0.
    if (( b_seats >= 7 )); then echo $(( $(transport_cost) / 10 )); else echo 0; fi
}

# Ei function room er mot kharoch ber kore.
room_cost() {
    # sum 0 theke shuru.
    local i sum=0
    # Prottek room type er jonno: room shonkha guN room er dam, sum e jog kori.
    for i in 0 1 2; do sum=$(( sum + ROOMS[i] * ROOM_PRICE[i] )); done
    # Mot ta ferot dei.
    echo $sum
}

# Mot dam = room kharoch + transport kharoch - discount.
calc_total() { echo $(( $(room_cost) + $(transport_cost) - $(discount) )); }

# Ei function room gulo ke text banay, jemon 'Single x 2, Double x 1'. $1 = separator (screen e ', ', file e ';').
rooms_text() {
    # text khali diye shuru.
    local i text=""
    # Prottek room type dekhi.
    for i in 0 1 2; do
        # Jei type er room 0 er beshi, tar naam ar shonkha text e jure dei. ${text:+$text$1} mane text e age kichu thakle age separator boshai.
        if (( ROOMS[i] > 0 )); then text="${text:+$text$1}${ROOM_TYPES[i]} x ${ROOMS[i]}"; fi
    done
    # ${text:-none} mane text khali thakle 'none' dekhai, na hole text ta ferot dei.
    echo "${text:-none}"
}

# ---------------- 5. Availability ----------------

# Ei function ber kore ekta destination e, ekta date e, ekta gari te koto seat baki. $1 = date, $2 = destination, $3 = gari er number.
seats_left() {
    # Awk diye duita file porchi, ek ekta kore. -F, mane comma diye column alada. -v diye bash er variable awk e pathai.
    # col = gari er number + 6, karon hotels.csv te Bus 6 number column e, Train 7, Plane 8.
    # Prothome hotels.csv theke oi destination er shob hotel er seat jog kori (total). Tarpor bookings.csv theke ager booking er seat biyog kori.
    awk -F, -v date="$1" -v dest="$2" -v vehicle="${VEHICLES[$3]}" -v col=$(($3 + 6)) '
        # Prothom file (hotels.csv) porar shomoy: FNR holo ei file er line number, NR holo shob file mile line number, dui ta soman mane ekhono prothom file.
        # Header (line 1) bad diye, jei line er destination ($1) mille jay tar seat ($col) total e jog kori. next mane pore line e jao.
        FNR == NR { if (FNR > 1 && $1 == dest) total += $col; next }
        # Dwitiyo file (bookings.csv) porar shomoy: header bad diye, jei booking er date ($2), destination ($7) ar gari ($8) mille jay tar seat ($9) total theke biyog kori.
        FNR > 1 && $2 == date && $7 == dest && $8 == vehicle { total -= $9 }
        # Shob line porar por (END) total print kori. total 0 er cheye kom hole 0 print kori, jate negative na ashe.
        END { print (total > 0 ? total : 0) }' "$HOTELS" "$BOOKING_FILE"
}

# Ei function ber kore ekta hotel e, ekta date e, ekta room type er koto room baki. $1 = date, $2 = destination, $3 = hotel, $4 = room type er number.
rooms_left() {
    # Eta o awk diye kori. col = room type er number + 3, karon hotels.csv te Single 3 number column e, Double 4, Family 5.
    # Prothome hotels.csv theke oi hotel er room shonkha nei. Tarpor bookings.csv er Rooms column (jemon 'Single x 2;Double x 1') bhenge oi type er ager booking kora room biyog kori.
    awk -F, -v date="$1" -v dest="$2" -v hotel="$3" -v room="${ROOM_TYPES[$4]}" -v col=$(($4 + 3)) '
        # Prothom file: jei line e destination ($1) ar hotel ($2) mille jay, tar room shonkha ($col) total e rakhi.
        FNR == NR { if (FNR > 1 && $1 == dest && $2 == hotel) total = $col; next }
        # Dwitiyo file: jei booking er date ($2), destination ($7) ar hotel ($10) mille jay, tar jonno nicher kaj kori.
        FNR > 1 && $2 == date && $7 == dest && $10 == hotel {
            # Rooms column ($11) ke ; diye bhenge parts array te rakhi. n = koyta part holo.
            n = split($11, parts, ";")
            # Prottek part ke space diye bhenge w array te rakhi. w[1] = room er naam, w[3] = shonkha. Naam mille gele total theke biyog kori.
            for (i = 1; i <= n; i++) { split(parts[i], w, " "); if (w[1] == room) total -= w[3] }
        }
        # Shob line porar por total print kori, 0 er cheye kom hole 0.
        END { print (total > 0 ? total : 0) }' "$HOTELS" "$BOOKING_FILE"
}

# ---------------- 6. Receipt, voucher, save, find ----------------

# Ei function receipt dekhay. Screen e dekhano ar voucher file e save kora, dui kajei eta use hoy, tai plain text banalam.
show_receipt() {
    # i ekta loop variable.
    local i
    echo
    echo "================================================"
    # Heading majhkhane dekhai (width 46).
    center "TRAVEL AGENCY  -  Booking Confirmation" 46
    # Booking ID majhkhane dekhai.
    center "BOOKING ID : $b_id" 46
    echo "================================================"
    echo "  Name        : $b_name"
    echo "  Mobile      : $b_mobile"
    echo "  Email       : $b_email"
    echo "  Address     : $b_address"
    echo "------------------------------------------------"
    echo "  Travel date : $b_date"
    echo "  Destination : $b_dest"
    # Gari er naam ar koto seat dekhai. ${VEHICLES[b_v]} mane array theke b_v number er gari.
    echo "  Vehicle     : ${VEHICLES[b_v]} ($b_seats seats)"
    echo "  Hotel       : $b_hotel"
    # Room gulo dekhai, rooms_text ', ' diye (comma diye alada kore).
    echo "  Rooms       : $(rooms_text ', ')"
    echo "------------------------------------------------"
    # Transport er hishab ek line e: 'gari x seat @ dam', ar oi tar total.
    # printf te %-32s mane bam dike 32 jaygar text, %8s mane dan dike 8 jaygar amount. Tai shob line shundor kore shajano thake.
    printf '  %-32s %8s BDT\n' "${VEHICLES[b_v]} x $b_seats @ ${SEAT_PRICE[b_v]}" "$(transport_cost)"
    # Discount thakle (0 er beshi)...
    if (( $(discount) > 0 )); then
        # ...alada line e minus kore dekhai.
        printf '  %-32s %8s BDT\n' "Transport discount (10%)" "- $(discount)"
    fi
    # Prottek room type er jonno loop.
    for i in 0 1 2; do
        # Jei room booking hoyeche shudhu segulo dekhai.
        if (( ROOMS[i] > 0 )); then
            # Room er hishab: 'type x shonkha @ dam', ar tar total (shonkha guN dam).
            printf '  %-32s %8s BDT\n' "${ROOM_TYPES[i]} room x ${ROOMS[i]} @ ${ROOM_PRICE[i]}" "$(( ROOMS[i] * ROOM_PRICE[i] ))"
        fi
    done
    echo "------------------------------------------------"
    # Shobshesh e mot dam (b_total) dekhai.
    printf '  %-32s %8s BDT\n' "TOTAL" "$b_total"
    echo "================================================"
    echo "  Booked on $b_created"
    echo "  Please show your Booking ID at check-in."
    echo "================================================"
}

# Ei function receipt ke voucher file hishebe save kore, printer thakle print o kore.
print_voucher() {
    # mkdir -p vouchers folder banay. Age theke thakle error dey na.
    mkdir -p "$VOUCHER_DIR"
    # show_receipt er output screen e na diye file e lekhi (>). File er naam hobe vouchers/BookingID.txt.
    show_receipt > "$VOUCHER_DIR/$b_id.txt"
    # Save holo, ta janai.
    ok "Voucher saved: $VOUCHER_DIR/$b_id.txt"
    # command -v lp mane printer command ache kina check kori. Thakle (&&) file ta printer e pathai, ar shob output /dev/null te lukai.
    command -v lp > /dev/null 2>&1 && lp "$VOUCHER_DIR/$b_id.txt" > /dev/null 2>&1 && ok "Sent to the printer."
}

# Ei function jiggesh kore print korbe kina. Y dile (&&) voucher print kore. Notun booking ar purono booking dekhar por, dui jaygay use hoy.
offer_voucher() { ask_yes_no "Print booking details?" && print_voucher; }

# Ei function bookings.csv theke ID diye booking khuje ene variable gulo te bhore dey. View Booking e eta use hoy.
load_booking() {
    # Variable gulo.
    local line vehicle rooms i pattern
    # awk diye header bad dei (NR > 1), prothom column ($1) ID er shathe mille gele oi line print kori (print; exit mane prothom ta pele thamo). Line ta line variable e rakhi.
    line=$(awk -F, -v id="$1" 'NR > 1 && $1 == id {print; exit}' "$BOOKING_FILE")
    # Line khali mane ID nai, tai return 1 (fail) kori.
    [ -n "$line" ] || return 1
    # Age purono data muchhe nei.
    new_booking
    # IFS=, mane comma diye bhag koro. read diye CSV line ta 13 ta variable e ek ek kore rakhi. <<< diye line ta input hishebe dei.
    IFS=, read -r b_id b_date b_name b_mobile b_email b_address b_dest vehicle b_seats b_hotel rooms b_total b_created <<< "$line"
    # ${b_address//;/,} mane shob ; ke , banai. Karon save er shomoy address er comma ; kora hoyechilo.
    b_address=${b_address//;/,}
    # Tin gari / room type er jonno loop.
    for i in 0 1 2; do
        # File e gari er naam (jemon Bus) mille gele tar number (index) b_v e rakhi.
        [ "${VEHICLES[i]}" = "$vehicle" ] && b_v=$i
        # Room er jonno pattern banai, jemon 'Single x ([0-9]+)'. () er bhitore er number ta pore pawa jabe.
        pattern="${ROOM_TYPES[i]} x ([0-9]+)"
        # Rooms text e pattern mille gele BASH_REMATCH[1] (shonkha) ta ROOMS[i] e rakhi.
        [[ "$rooms" =~ $pattern ]] && ROOMS[i]=${BASH_REMATCH[1]}
    done
    # Shob thik, return 0 kori.
    return 0
}

# Ei function random Booking ID banay: BK + 5 digit, jemon BK12345. RANDOM % 90000 + 10000 mane 10000 theke 99999 er moddhe number.
random_id() { echo "BK$(( RANDOM % 90000 + 10000 ))"; }

# Ei function booking ke file e save kore.
save_booking() {
    # i loop er variable.
    local i
    # Save korar age abar check kori seat ekhono ache kina, karon majhe onno keu book kore felte pare. Jototuku seat chai tar cheye baki kom hole...
    if (( b_seats > $(seats_left "$b_date" "$b_dest" "$b_v") )); then
        # ...error message FLASH e rakhi...
        FLASH="Sorry !!! The seats were just taken by another booking. Please choose again."
        # ...ar return 1 (fail) kori.
        return 1
    fi
    # Room er jonno o ekoi check, prottek type er jonno.
    for i in 0 1 2; do
        # Jototuku room chai, baki ache tar cheye kom hole...
        if (( ROOMS[i] > $(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i") )); then
            # ...error message FLASH e rakhi...
            FLASH="Sorry !!! The rooms were just taken by another booking. Please choose again."
            # ...ar return 1 (fail) kori.
            return 1
        fi
    done

    # Notun random ID banai.
    b_id=$(random_id)
    # grep -q diye dekhi ei ID diye shuru kono line bookings.csv e age theke ache kina. Thakle...
    while grep -q "^$b_id," "$BOOKING_FILE"; do
        # ...notun ID banai, jotokkhon unique na hoy.
        b_id=$(random_id)
    done
    # Mot dam hishab kore b_total e rakhi.
    b_total=$(calc_total)
    # Ekhonkar shomoy Bangladesh time e rakhi (jemon 07-12-2026 03:45 PM).
    b_created=$(bd_date '+%d-%m-%Y %I:%M %p')
    # Booking er shob tottho ek line e comma diye likhe bookings.csv er shesh e jure dei (>> diye). Eta-i amar database er ek ta row.
    # ${b_address//,/;} mane address er comma ; kori, nahole notun column hoye jabe. Room gulo ; diye alada kora thake ($(rooms_text ';')).
    echo "$b_id,$b_date,$b_name,$b_mobile,$b_email,${b_address//,/;},$b_dest,${VEHICLES[b_v]},$b_seats,$b_hotel,$(rooms_text ';'),$b_total,$b_created" >> "$BOOKING_FILE"
}

# ---------------- 7. Book Travel ----------------

# Ei function customer er tottho nei: naam, mobile, email, address. Edit korle ager value default hishebe dekhay.
customer_step() {
    # digits variable.
    local digits
    echo; echo "--- Customer Details ---"; echo

    # Naam nei. ask_required, tai khali dile abar jiggesh korbe. Default hishebe ager naam.
    ask_required "Full name" "$b_name"
    # ${ANSWER//,/ } mane naam er comma space e bodlai, nahole CSV file bhenge jabe.
    b_name=${ANSWER//,/ }

    # Mobile er jonno loop, thik na hole abar jiggesh kori.
    while true; do
        # Mobile jiggesh kori. ${b_mobile:1} mane ager number er prothom character (0) bad diye default dekhai.
        ask "Mobile number" "${b_mobile:1}"
        # Number ke clean_mobile diye porishkar kori.
        digits=$(clean_mobile "$ANSWER")
        # Regex check kori 10 digit er BD number kina: 1 diye shuru, tarpor 3 theke 9, tarpor 8 ta digit. Thik hole && break diye loop theke ber hoi.
        [[ "$digits" =~ ^1[3-9][0-9]{8}$ ]] && break
        # Bhul hole error dekhai.
        error "Invalid mobile number !!! Example: 01712345678 (operator code 013 - 019)."
    done
    # Shuru te 0 jure mobile number rakhi (01XXXXXXXXX).
    b_mobile="0$digits"

    # Email er jonno loop.
    while true; do
        # Email jiggesh kori.
        ask "Email (example: name123@gmail.com)" "$b_email"
        # ${ANSWER,,} mane shob chhoto hater (lowercase) kori.
        ANSWER=${ANSWER,,}
        # Regex check: shudhu chhoto hater letter ar number, tarpor @gmail.com. Thik hole break.
        [[ "$ANSWER" =~ ^[a-z0-9]+@gmail\.com$ ]] && break
        # Bhul hole error dekhai.
        error "Invalid email !!! Use small letters and numbers, ending with @gmail.com."
    done
    # Thik email ta b_email e rakhi.
    b_email="$ANSWER"

    # Address nei. ask_required, tai khali dile abar jiggesh korbe.
    ask_required "Address" "$b_address"
    # Address ta rakhi. Comma ekhane thakbe, file e save er shomoy ; hobe.
    b_address=$ANSWER
}

# Ei function travel date nei. ENTER dile ajker date, ar 25-12-2027, 25/12/2027, 25.12.2027 shob cholbe.
get_date() {
    # message variable, check_date er error message rakhar jonno.
    local message
    # Shothik date na dewa porjonto loop.
    while true; do
        # Date jiggesh kori.
        ask "Travel date (press ENTER for today, or type another date in dd-mm-yyyy)" ""
        # -z mane 'khali'. Khali hole ajker date boshai.
        [ -z "$ANSWER" ] && ANSWER=$(bd_date +%d-%m-%Y)
        # / . ba space ke - banai (${ANSWER//[\/. ]/-}), jate shob format ek hoy.
        ANSWER=${ANSWER//[\/. ]/-}
        # check_date diye check kori, output (error message) message e rakhi. Thik hole (success) break diye loop theke ber hoi.
        if message=$(check_date "$ANSWER"); then break; fi
        # Bhul hole karon dekhai.
        error "$message"
    done
    # Thik date ta b_date e rakhi.
    b_date="$ANSWER"
}

# Ei function destination gulor list dekhay ar user ke ekta bachte dey.
get_destination() {
    # list variable.
    local list
    # tail -n +2 diye header bad dei, cut -d, -f1 diye prothom column (destination) nei, awk diye khali ar duplicate line bad dei.
    # mapfile -t list diye output er prottek line ke array list er ek ek item e rakhi.
    mapfile -t list < <(tail -n +2 "$HOTELS" | cut -d, -f1 | awk 'NF && !seen[$0]++')
    # menu function diye list dekhai. "${list[@]}" mane array er shob item.
    menu "Select destination" "${list[@]}"
    # Je destination niyeche (PICKED) ta b_dest e rakhi.
    b_dest="$PICKED"
}

# Ei function gari ar seat shonkha nei. Shob gari sold out hole return 1 kore.
get_vehicle() {
    # Variable gulo. seats ekta array.
    local i msg left seats=()
    # Bus, Train, Plane prottek tar baki seat seats_left diye ber kori.
    for i in 0 1 2; do seats[i]=$(seats_left "$b_date" "$b_dest" "$i"); done
    # Tin gari er mot seat 0 hole...
    if (( seats[0] + seats[1] + seats[2] == 0 )); then
        # ...error dekhai...
        error "No seats available on $b_date !!! Please choose another date or destination."
        # ...ar return 1 kori. Tahole trip_step abar date theke shuru korbe.
        return 1
    fi

    # Sold out gari newa jabe na, tai thik gari na pawa porjonto loop.
    while true; do
        echo; echo "Select vehicle"
        # Tin gari er list dekhai.
        for i in 0 1 2; do
            # Normally 'N seats left' likhi, seat 0 hole 'Sold out'.
            msg="${seats[i]} seats left"; (( seats[i] == 0 )) && msg="Sold out"
            # printf diye shundor kore line print kori: number, gari er naam, dam, ar message.
            printf '   %s. %-6s %5s BDT / seat   %s\n' "$((i + 1))" "${VEHICLES[i]}" "${SEAT_PRICE[i]}" "$msg"
        done
        echo
        # 1 theke 3 er moddhe choice nei.
        ask_number "Enter your choice" 1 3
        # Menu number (1,2,3) theke index (0,1,2) banai.
        b_v=$((ANSWER - 1))
        # Oi gari te seat thakle (0 er beshi) break diye loop theke ber hoi.
        (( seats[b_v] > 0 )) && break
        # Sold out hole error dekhai, abar choice nite hobe.
        error "${VEHICLES[b_v]} is sold out !!! Please choose another vehicle."
    done

    # Chosen gari te koto seat baki ta left e rakhi.
    left=${seats[b_v]}
    # Offer er kotha janai.
    echo "  Offer: book 7 or more seats and get 10% off the transport cost."
    # 1 theke baki seat porjonto shonkha nei.
    ask_number "Number of seats (maximum: $left)" 1 "$left"
    # Seat shonkha b_seats e rakhi.
    b_seats=$ANSWER
    # 7 ba beshi hole discount message dekhai.
    if (( b_seats >= 7 )); then ok "You get a 10% discount on transport!"; fi
}

# Ei function hotel nei. Jar kono room baki nai seta newa jabe na.
get_hotel() {
    # Variable gulo.
    local i total list
    # Thik hotel na pawa porjonto loop.
    while true; do
        # awk diye hotels.csv theke chosen destination er hotel er naam (2nd column) gulo ene array list e rakhi.
        mapfile -t list < <(awk -F, -v dest="$b_dest" 'NR > 1 && $1 == dest {print $2}' "$HOTELS")
        # Menu dekhai.
        menu "Select hotel" "${list[@]}"
        # Je hotel niyeche ta b_hotel e rakhi.
        b_hotel="$PICKED"
        # total 0 theke shuru.
        total=0
        # Single, Double, Family er baki room jog kori.
        for i in 0 1 2; do total=$(( total + $(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i") )); done
        # Ektao room baki thakle (total 0 er beshi) return, mane hotel thik.
        (( total > 0 )) && return
        # Na hole error dekhai, loop abar cholbe, onno hotel nite hobe.
        error "$b_hotel has no rooms left on $b_date !!! Please choose another hotel."
    done
}

# Ei function room type ar shonkha nei. Ekadhik type nite pare. Age choose kora type abar choose korle shonkha bodlano jay, 0 dile bad.
get_rooms() {
    # Variable gulo.
    local i left msg
    # Shuru te kono room nai.
    ROOMS=(0 0 0)
    # Loop, user shesh na kora porjonto.
    while true; do
        echo; echo "Select room type"
        # Tin room type er list dekhai.
        for i in 0 1 2; do
            # Ei type er baki room ber kori.
            left=$(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i")
            # Normally 'N available' likhi.
            msg="$left available"
            # 0 hole 'none available'.
            (( left == 0 )) && msg="none available"
            # Age choose kora thakle '(you chose N)' jure dei.
            (( ROOMS[i] > 0 )) && msg="$left available   (you chose ${ROOMS[i]})"
            # printf diye shundor kore line print kori: number, type, dam, message.
            printf '   %s. %-7s %5s BDT / room   %s\n' "$((i + 1))" "${ROOM_TYPES[i]}" "${ROOM_PRICE[i]}" "$msg"
        done
        echo
        # Room type nei (1 theke 3).
        ask_number "Enter your choice" 1 3
        # Number theke index banai.
        i=$((ANSWER - 1))
        # Chosen type er baki room ber kori.
        left=$(rooms_left "$b_date" "$b_dest" "$b_hotel" "$i")
        # Baki 0 hole error dekhai ar continue diye loop er shuru te jai.
        if (( left == 0 )); then error "None available !!! Please choose another type."; continue; fi

        # Ei type age choose kora thakle...
        if (( ROOMS[i] > 0 )); then
            # ...message dekhai...
            echo "  You already chose ${ROOMS[i]} ${ROOM_TYPES[i]} room(s). Type the new total number."
            # ...notun shonkha nei. 0 dile oi type bad hoye jabe.
            ask_number "New number of ${ROOM_TYPES[i]} rooms (maximum: $left, 0 = remove)" 0 "$left"
        # Notun type hole...
        else
            # ...kom kore 1 ta room nite hobe.
            ask_number "Number of ${ROOM_TYPES[i]} rooms (maximum: $left)" 1 "$left"
        fi
        # User er deya shonkha ROOMS array te rakhi.
        ROOMS[i]=$ANSWER

        echo
        # Tin type mile jodi mot room 0 hoy...
        if (( ROOMS[0] + ROOMS[1] + ROOMS[2] == 0 )); then
            # ...error dekhai, karon kom kore 1 ta room lagbe.
            error "No room selected !!! Please book at least one room."
        # Na hole jiggesh kori aro room add ba change korbe kina. ! mane na, tai N dile...
        elif ! ask_yes_no "Add or change another room type?"; then
            # ...function shesh (return).
            return
        fi
    done
}

# Ei function trip er shob tottho nei, ek ek kore.
trip_step() {
    echo; echo "--- Trip Details ---"; echo
    # Loop, karon seat na thakle abar date theke shuru korte hobe.
    while true; do
        # Date nei.
        get_date
        # Destination nei.
        get_destination
        # Gari ar seat nei. get_vehicle success hole && break diye loop theke ber hoi, fail hole loop abar cholbe.
        get_vehicle && break
    done
    # Hotel nei.
    get_hotel
    # Room nei.
    get_rooms
}

# Ei function save korar age shob tottho ar mot dam dekhay.
show_confirmation() {

    title "CONFIRM YOUR BOOKING"
    echo
    # Discount thakle message dekhai.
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
    # Transport kharoch discount er por dekhai (transport - discount).
    echo "   Transport cost : $(( $(transport_cost) - $(discount) )) BDT"
    echo "   Room cost      : $(room_cost) BDT"
    echo "   TOTAL PRICE    : $(calc_total) BDT"
    echo
    echo "   [Y] Confirm booking"
    echo "   [C] Edit customer details"
    echo "   [T] Edit trip details"
    echo "   [N] Cancel booking"
    echo
}

# Ei function pura booking er kaj kore. Main menu theke option 1 dile eta cholbe.
book_travel() {
    # Purono data muchhe nei.
    new_booking
    title "NEW BOOKING"
    customer_step
    trip_step

    # Confirm er loop. Save ba cancel na hoya porjonto ekhane thakbe.
    while true; do
        # Summary dekhai.
        show_confirmation
        # Y, C, T, N er jonno loop...
        while true; do
            # Choice jiggesh kori.
            ask "Your choice" ""
            # Regex check: shudhu Y, C, T ba N (boro ba chhoto hater). Thik hole break.
            [[ "$ANSWER" =~ ^[YyCcTtNn]$ ]] && break
            # Na hole error dekhai.
            error "Invalid choice !!! Please enter Y, C, T or N."
        done
        # Choice onujayi kaj kori.
        case "$ANSWER" in
            # C dile customer abar edit kori, tarpor loop er karone summary abar dekhabe.
            [Cc]) customer_step ;;
            # T dile trip abar edit kori.
            [Tt]) trip_step ;;
            # N dile 'cancelled' bole return diye function theke ber hoi, kichu save hoy na.
            [Nn]) echo; echo "  Booking cancelled."; return ;;
            # Y dile save_booking kori. Save hole break diye loop theke ber hoi.
            [Yy]) if save_booking; then break; fi
                  # Save na hole (seat/room onno keu niye nilo) error (FLASH) dekhai ar trip abar nei.
                  error "$FLASH"; trip_step ;;
        esac
    done

    title "BOOKING SUCCESSFUL"
    # Booking ID dekhai.
    ok "Your Booking ID is: $b_id"
    # Receipt dekhai.
    show_receipt
    echo
    # Voucher print korbe kina jiggesh kori.
    offer_voucher
}

# ---------------- 8. View Booking and Main Menu ----------------

# Ei function ID diye purono booking dekhay. Main menu er option 2 dile eta cholbe.
view_booking() {
    title "VIEW BOOKING"
    # Loop, jate ekadhik booking dekha jay.
    while true; do
        # Booking ID jiggesh kori.
        ask "Enter Booking ID (example: BK12345)" ""
        # ${ANSWER^^} mane boro hater kore load_booking e pathai, jate bk12345 likhleo cholbe. ! mane na, tai na pele...
        if ! load_booking "${ANSWER^^}"; then
            # ...error dekhai...
            error "Booking ID not found !!!"
            # ...ar return diye function shesh kori.
            return
        fi
        show_receipt
        echo
        offer_voucher
        # Aro booking khujbe kina jiggesh kori. N dile (|| return) function shesh.
        ask_yes_no "Search another booking?" || return
    done
}

# Ekhan theke asol program shuru. Uporer shob function shudhu banano chhilo, call na korle kono kaj korto na.
# ---------------- Program starts here ----------------
# Welcome banner ekbar dekhai.
echo ""; echo "$LINE"
center "TRAVEL AGENCY BOOKING SYSTEM" 60
center "Plan your trip. Book in minutes." 60
echo "$LINE"

# Main menu loop. Exit na dewa porjonto bar bar ashbe.
while true; do
    title "MAIN MENU"
    echo "   1. Book Travel"
    echo "   2. View Booking by ID"
    echo "   3. Exit"
    echo
    # User er choice nei (1 theke 3). Bhul dile ekhanei error dekhabe.
    ask_number "Enter your choice" 1 3
    # Choice onujayi kaj: 1 hole book_travel, 2 hole view_booking, 3 hole goodbye bole exit 0 (program shesh, 0 mane thik).
    case "$ANSWER" in
        1) book_travel ;;
        2) view_booking ;;
        3) echo; echo "  Thank you for using Travel Agency. Goodbye!"; echo; exit 0 ;;
    esac
done
