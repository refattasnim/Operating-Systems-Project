# ✈️ Travel Agency Booking System

A terminal-based **Travel Agency Booking System** built with **Bash Shell Scripting** as an Operating Systems Lab project. Users can book travel packages (transport + hotel rooms), check live availability, get a receipt and printable voucher, and look up old bookings by a unique Booking ID.

> **Operating Systems Lab Project** · Course Code: CSE 210
> Department of Computer Science and Engineering, Bangladesh University of Business and Technology (BUBT)

| | |
|---|---|
| **Presented by** | Refat Tasnim (ID: 20255103075) |
| **Submitted to** | Mahbuba Habib, Lecturer, Department of CSE, BUBT |

---

## 📌 Project Overview

The system has two main features:

1. **Book Travel**: enter customer details, choose trip details, confirm the booking, and get a receipt.
2. **View Booking**: find a previous booking by its Booking ID and print the voucher again.

---

## ✨ Features

- Five travel destinations, each with five hotels
- Three transport options (Bus, Train, Plane) and three room types (Single, Double, Family)
- Mobile number, email and date validation (wrong input is asked again, no crash)
- Press **ENTER** to select today's date automatically
- Real-time seat and room availability, with sold-out options blocked
- Overbooking prevention: availability is checked again just before saving
- 10% transport discount for 7 or more seats
- Automatic price calculation
- Confirmation screen with **edit customer**, **edit trip** and **cancel** options
- Unique Booking ID (`BK` + 5 digits, example: `BK23824`)
- Bookings stored in CSV format
- Receipt on screen and printable voucher saved as a text file

---

## 🛠️ Technologies Used

- Bash Shell Scripting
- AWK
- CSV file handling
- Standard Linux utilities (`sed`, `grep`, `tr`, `cut`, `date`)
- Visual Studio Code (code editor)
- Git Bash (terminal)
- Git and GitHub (version control)

---

## 📍 Available Destinations

Cox Bazar · Sundarban · Saint Martin · Sajek · Sylhet

---

## 💰 Pricing

| Transport | Price per Seat |
|---|---:|
| Bus | 500 BDT |
| Train | 800 BDT |
| Plane | 3000 BDT |

| Room Type | Price per Room |
|---|---:|
| Single | 2000 BDT |
| Double | 3500 BDT |
| Family | 5000 BDT |

**Discount policy:** booking 7 or more seats gives a 10% discount on the transport cost only (rooms get no discount).

**Total Price = Room Cost + Transport Cost − Discount**

**Example:** 10 train seats + 1 Double room + 2 Family rooms

```text
Train x 10 @ 800             8000 BDT
Transport discount (10%)    - 800 BDT
Double room x 1 @ 3500       3500 BDT
Family room x 2 @ 5000      10000 BDT
TOTAL                       20700 BDT
```

---

## 📂 Project Structure

```text
Operating-Systems-Project/
│
├── travelagency.sh     # main Bash script (all functions and booking logic)
├── hotels.csv          # INPUT: destinations, hotels, rooms and seats
├── bookings.csv        # OUTPUT: one line for every booking
├── vouchers/           # OUTPUT: printable voucher files
│   └── BK23824.txt
│
├── Travel Agency Booking System Project Rrport.pdf        # project report 
├── Travel Agency Booking System.pptx                      # presentation slides
├── Travel Agency Booking System.pdf                       # presentation (PDF)
├── Travel Agency Booking System Script.pdf                # presentation script
│
└── README.md
```

---

## 🚀 How to Run

**Requirements:** Linux, or Windows with WSL / Git Bash, with **Bash 4.0 or newer**, `awk` and GNU `date`.
(macOS users: the default Bash is version 3 and will not work. Install a newer one with `brew install bash`.)

```bash
# 1. Clone the repository
git clone https://github.com/refattasnim/Operating-Systems-Project.git

# 2. Open the project folder
cd Operating-Systems-Project

# 3. Give execute permission
chmod +x travelagency.sh

# 4. Run the application (always from the project folder)
./travelagency.sh
```

If `bookings.csv` is missing, the script creates it automatically.

---

## 🖥️ Main Menu

```text
TRAVEL AGENCY BOOKING SYSTEM
Plan your trip. Book in minutes.

MAIN MENU
   1. Book Travel
   2. View Booking by ID
   3. Exit

Enter your choice:
```

---

## 📸 Application Workflow

1. Enter customer information (name, mobile, email, address).
2. Select travel date and destination.
3. Choose transport and number of seats.
4. Select a hotel and room types.
5. Review the booking summary, then choose:
   - `Y` confirm and save
   - `C` edit customer details
   - `T` edit trip details
   - `N` cancel
6. Receive a Booking ID and receipt.
7. Save or print the voucher.

To see an old booking, choose **2. View Booking by ID** and type the ID (small letters like `bk23824` also work).

---

## ✅ Input Validation

| Field | Rule |
|---|---|
| Name / Address | Cannot be empty |
| Mobile | Bangladesh format `01XXXXXXXXX` (operator code 013 to 019). `+880` and `880` are cleaned automatically |
| Email | Small letters and numbers only, must end with `@gmail.com` |
| Date | `dd-mm-yyyy` (`/` and `.` also accepted), must be a real date, not in the past, not more than 2 years ahead (Bangladesh time, UTC+6) |
| Seats / Rooms | A number from 1 up to the number still available |

---

## 🗂️ Data Files

**`hotels.csv`** (input)

```text
Destination,Hotel,Single,Double,Family,Bus,Train,Plane
Cox Bazar,Sayeman Beach Resort,50,50,30,50,50,30
```

Columns 3 to 5 are the room counts of that hotel. Columns 6 to 8 are the seat counts, and the seats of a destination are the sum of its hotels' rows. To add a hotel or destination, just add a new line.

**`bookings.csv`** (output)

```text
BookingID,TravelDate,Name,Mobile,Email,Address,Destination,Vehicle,Seats,Hotel,Rooms,TotalPrice,BookedOn
BK23824,13-12-2026,Refat Tasnim,01401609554,refat@gmail.com,Mirpur; Dhaka,Cox Bazar,Train,10,Sayeman Beach Resort,Double x 1;Family x 2,20700,05-12-2026 12:11 PM
```

Commas inside the address and rooms columns are saved as `;` so they do not break the CSV columns. They are changed back when the booking is shown.

**`vouchers/<BookingID>.txt`** (output): a plain-text copy of the receipt. If a printer is available (`lp` command), it is also sent to the printer.

---

## 🧠 How the Code Works

| Section | What it does |
|---|---|
| 1. Settings | File names, vehicle and room arrays, prices |
| 2. Screen and input helpers | `ask`, `ask_number`, `ask_yes_no`, `menu`, `title` |
| 3. Validation | `clean_mobile`, `check_date` |
| 4. Booking data and price | `transport_cost`, `discount`, `room_cost`, `calc_total` |
| 5. Availability | `seats_left`, `rooms_left` (AWK reads `hotels.csv` and `bookings.csv`) |
| 6. Receipt, voucher, save, find | `show_receipt`, `print_voucher`, `save_booking`, `load_booking` |
| 7. Book Travel | `customer_step`, `trip_step`, `show_confirmation`, `book_travel` |
| 8. View Booking and Main Menu | `view_booking` and the main menu loop |

**Concepts practiced:** functions, arrays, loops, `case` statements, regular expressions, input validation, AWK, file handling, date and time zones.

---

## 🧾 Sample Output

```text
================================================
    TRAVEL AGENCY  -  Booking Confirmation
             BOOKING ID : BK23824
================================================
  Name        : Refat Tasnim
  Mobile      : 01401609554
  Email       : refat@gmail.com
  Address     : Mirpur, Dhaka
------------------------------------------------
  Travel date : 13-12-2026
  Destination : Cox Bazar
  Vehicle     : Train (10 seats)
  Hotel       : Sayeman Beach Resort
  Rooms       : Double x 1, Family x 2
------------------------------------------------
  Train x 10 @ 800                     8000 BDT
  Transport discount (10%)            - 800 BDT
  Double room x 1 @ 3500               3500 BDT
  Family room x 2 @ 5000              10000 BDT
------------------------------------------------
  TOTAL                               20700 BDT
================================================
  Booked on 05-12-2026 12:11 PM
  Please show your Booking ID at check-in.
================================================
```

---

## 🔮 Possible Future Improvements

- Cancel or edit a booking after it is saved
- Search bookings by name or mobile number
- Support more email providers (not only `@gmail.com`)
- Admin menu to add hotels and change prices without editing files

---

## 📚 Academic Information

- **Project Title:** Travel Agency Booking System
- **Project Type:** Operating Systems Lab Project
- **Course:** Operating Systems Lab (Course Code: CSE 210)
- **Department:** Computer Science and Engineering
- **Institution:** Bangladesh University of Business and Technology (BUBT)

---

## 👨‍💻 Author

**Refat Tasnim**
Department of Computer Science and Engineering, BUBT

GitHub: [@refattasnim](https://github.com/refattasnim)

---

⭐ If you find this project useful, feel free to explore the source code.
