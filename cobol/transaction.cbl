
       >>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TRANSACTION-MANAGEMENT.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TRANS-FILE
        ASSIGN TO "data/transactions.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FILE-STATUS.

DATA DIVISION.
FILE SECTION.
FD TRANS-FILE.
01 TRANS-RECORD.
    05 TRANS-ID       PIC X(10).
    05 CLIENT-ID      PIC X(10).
    05 AGENCY         PIC X(15).
    05 TRANS-TYPE     PIC X(40).
    05 TRANS-DATE     PIC X(10).
    05 DEADLINE       PIC X(10).
    05 TRANS-STATUS   PIC X(15).

WORKING-STORAGE SECTION.
01 WS-CHOICE         PIC X.
01 WS-EOF            PIC X VALUE "N".
01 WS-FILE-STATUS    PIC XX.

PROCEDURE DIVISION.

MAIN-MENU.
    PERFORM UNTIL WS-CHOICE = "3"
        DISPLAY " "
        DISPLAY "================================"
        DISPLAY "   DOCUTRACK TRANSACTION MODULE"
        DISPLAY "================================"
        DISPLAY "1. Register Transaction"
        DISPLAY "2. View Transactions"
        DISPLAY "3. Exit"
        DISPLAY "Enter choice: "
        ACCEPT WS-CHOICE

        EVALUATE WS-CHOICE
            WHEN "1"
                PERFORM REGISTER-TRANSACTION
            WHEN "2"
                PERFORM VIEW-TRANSACTIONS
            WHEN "3"
                DISPLAY "Returning to main menu..."
            WHEN OTHER
                DISPLAY "Invalid choice."
        END-EVALUATE
    END-PERFORM

    STOP RUN.

REGISTER-TRANSACTION.
    DISPLAY " "
    DISPLAY "===== NEW TRANSACTION ====="

    INITIALIZE TRANS-RECORD

    DISPLAY "Transaction ID: "
    ACCEPT TRANS-ID

    DISPLAY "Client ID: "
    ACCEPT CLIENT-ID

    DISPLAY "Agency (BIR/SSS/HDMF/SEC): "
    ACCEPT AGENCY

    DISPLAY "Transaction Type: "
    ACCEPT TRANS-TYPE

    DISPLAY "Date Created (YYYY-MM-DD): "
    ACCEPT TRANS-DATE

    DISPLAY "Deadline (YYYY-MM-DD): "
    ACCEPT DEADLINE

    MOVE "PENDING" TO TRANS-STATUS

    OPEN INPUT TRANS-FILE

    IF WS-FILE-STATUS = "35"
        OPEN OUTPUT TRANS-FILE
        CLOSE TRANS-FILE
    ELSE
        CLOSE TRANS-FILE
    END-IF

    OPEN EXTEND TRANS-FILE

    IF WS-FILE-STATUS = "00"
        WRITE TRANS-RECORD
        CLOSE TRANS-FILE
        DISPLAY "Transaction successfully saved!"
    ELSE
        DISPLAY "ERROR: Unable to save transaction."
    END-IF.

VIEW-TRANSACTIONS.
    DISPLAY " "
    DISPLAY "===== TRANSACTION RECORDS ====="

    OPEN INPUT TRANS-FILE

    IF WS-FILE-STATUS = "35"
        DISPLAY "No transaction records found."
    ELSE
        IF WS-FILE-STATUS = "00"
            MOVE "N" TO WS-EOF

            PERFORM UNTIL WS-EOF = "Y"
                READ TRANS-FILE
                    AT END
                        MOVE "Y" TO WS-EOF
                    NOT AT END
                        DISPLAY " "
                        DISPLAY "Transaction ID: " TRANS-ID
                        DISPLAY "Client ID: " CLIENT-ID
                        DISPLAY "Agency: " AGENCY
                        DISPLAY "Type: " TRANS-TYPE
                        DISPLAY "Date: " TRANS-DATE
                        DISPLAY "Deadline: " DEADLINE
                        DISPLAY "Status: " TRANS-STATUS
                        DISPLAY "----------------------------"
                END-READ
            END-PERFORM

            CLOSE TRANS-FILE
        ELSE
            DISPLAY "ERROR: Unable to open transaction file."
        END-IF
    END-IF.

