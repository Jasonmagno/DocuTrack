
       >>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. CLIENT-MANAGEMENT.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CLIENT-FILE
        ASSIGN TO "data/clients.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FILE-STATUS.

DATA DIVISION.
FILE SECTION.
FD CLIENT-FILE.
01 CLIENT-RECORD.
    05 CLIENT-ID       PIC X(10).
    05 CLIENT-NAME     PIC X(50).
    05 CONTACT-PERSON  PIC X(50).
    05 CONTACT-NUMBER  PIC X(15).
    05 CLIENT-EMAIL    PIC X(50).
    05 CLIENT-ADDRESS  PIC X(55).

WORKING-STORAGE SECTION.
01 WS-CHOICE          PIC X.
01 WS-SEARCH-ID       PIC X(10).
01 WS-FILE-STATUS     PIC XX.
01 WS-EOF             PIC X VALUE "N".
01 WS-FOUND           PIC X VALUE "N".

PROCEDURE DIVISION.

MAIN-MENU.
    PERFORM UNTIL WS-CHOICE = "4"
        DISPLAY " "
        DISPLAY "=================================="
        DISPLAY "       DOCUTRACK CLIENT MODULE"
        DISPLAY "=================================="
        DISPLAY "1. Register New Client"
        DISPLAY "2. View All Clients"
        DISPLAY "3. Search Client"
        DISPLAY "4. Return / Exit"
        DISPLAY "=================================="
        DISPLAY "Enter choice: "
        ACCEPT WS-CHOICE

        EVALUATE WS-CHOICE
            WHEN "1"
                PERFORM REGISTER-CLIENT
            WHEN "2"
                PERFORM VIEW-CLIENTS
            WHEN "3"
                PERFORM SEARCH-CLIENT
            WHEN "4"
                DISPLAY "Returning from Client Module..."
            WHEN OTHER
                DISPLAY "Invalid choice. Try again."
        END-EVALUATE
    END-PERFORM

    STOP RUN.

REGISTER-CLIENT.
    DISPLAY " "
    DISPLAY "===== CLIENT REGISTRATION ====="

    INITIALIZE CLIENT-RECORD

    DISPLAY "Client ID: "
    ACCEPT CLIENT-ID

    DISPLAY "Company Name: "
    ACCEPT CLIENT-NAME

    DISPLAY "Contact Person: "
    ACCEPT CONTACT-PERSON

    DISPLAY "Contact Number: "
    ACCEPT CONTACT-NUMBER

    DISPLAY "Email Address: "
    ACCEPT CLIENT-EMAIL

    DISPLAY "Address: "
    ACCEPT CLIENT-ADDRESS

    OPEN INPUT CLIENT-FILE

    IF WS-FILE-STATUS = "35"
        OPEN OUTPUT CLIENT-FILE
        CLOSE CLIENT-FILE
    ELSE
        CLOSE CLIENT-FILE
    END-IF

    OPEN EXTEND CLIENT-FILE

    IF WS-FILE-STATUS = "00"
        WRITE CLIENT-RECORD
        CLOSE CLIENT-FILE
        DISPLAY "Client successfully registered!"
    ELSE
        DISPLAY "ERROR: Unable to save client record."
    END-IF.

VIEW-CLIENTS.
    DISPLAY " "
    DISPLAY "===== REGISTERED CLIENTS ====="

    OPEN INPUT CLIENT-FILE

    IF WS-FILE-STATUS = "35"
        DISPLAY "No client records found."
    ELSE
        IF WS-FILE-STATUS = "00"
            MOVE "N" TO WS-EOF

            PERFORM UNTIL WS-EOF = "Y"
                READ CLIENT-FILE
                    AT END
                        MOVE "Y" TO WS-EOF
                    NOT AT END
                        DISPLAY " "
                        DISPLAY "Client ID: " CLIENT-ID
                        DISPLAY "Company: " CLIENT-NAME
                        DISPLAY "Contact: " CONTACT-PERSON
                        DISPLAY "Phone: " CONTACT-NUMBER
                        DISPLAY "Email: " CLIENT-EMAIL
                        DISPLAY "Address: " CLIENT-ADDRESS
                        DISPLAY "------------------------------"
                END-READ
            END-PERFORM

            CLOSE CLIENT-FILE
        ELSE
            DISPLAY "ERROR: Unable to open client file."
        END-IF
    END-IF.

SEARCH-CLIENT.
    DISPLAY " "
    DISPLAY "===== SEARCH CLIENT ====="

    DISPLAY "Enter Client ID: "
    ACCEPT WS-SEARCH-ID

    MOVE "N" TO WS-FOUND

    OPEN INPUT CLIENT-FILE

    IF WS-FILE-STATUS = "35"
        DISPLAY "No client records found."
    ELSE
        IF WS-FILE-STATUS = "00"
            MOVE "N" TO WS-EOF

            PERFORM UNTIL WS-EOF = "Y"
                READ CLIENT-FILE
                    AT END
                        MOVE "Y" TO WS-EOF
                    NOT AT END
                        IF CLIENT-ID = WS-SEARCH-ID
                            MOVE "Y" TO WS-FOUND
                            DISPLAY " "
                            DISPLAY "CLIENT FOUND!"
                            DISPLAY "Company: " CLIENT-NAME
                            DISPLAY "Contact: " CONTACT-PERSON
                            DISPLAY "Phone: " CONTACT-NUMBER
                            DISPLAY "Email: " CLIENT-EMAIL
                            DISPLAY "Address: " CLIENT-ADDRESS
                        END-IF
                END-READ
            END-PERFORM

            CLOSE CLIENT-FILE

            IF WS-FOUND = "N"
                DISPLAY "Client not found."
            END-IF
        ELSE
            DISPLAY "ERROR: Unable to open client file."
        END-IF
    END-IF.

