
       IDENTIFICATION DIVISION.
       PROGRAM-ID. DOCUTRACK.

       DATA DIVISION.
       WORKING-STORAGE SECTION.

       01 WS-CHOICE PIC 9.

       PROCEDURE DIVISION.

       MAIN-MENU.
           DISPLAY "================================"
           DISPLAY "         DOCUTRACK"
           DISPLAY " Document Monitoring System"
           DISPLAY "================================"
           DISPLAY "1. Client Management"
           DISPLAY "2. Transaction Management"
           DISPLAY "3. Document Monitoring"
           DISPLAY "4. Reports"
           DISPLAY "5. Exit"
           DISPLAY "================================"
           DISPLAY "Enter your choice: "
           ACCEPT WS-CHOICE

           EVALUATE WS-CHOICE
               WHEN 1
                   DISPLAY "CLIENT MANAGEMENT"
               WHEN 2
                   DISPLAY "TRANSACTION MANAGEMENT"
               WHEN 3
                   DISPLAY "DOCUMENT MONITORING"
               WHEN 4
                   DISPLAY "REPORTS"
               WHEN 5
                   DISPLAY "Thank you for using DocuTrack!"
                   STOP RUN
               WHEN OTHER
                   DISPLAY "Invalid choice. Try again."
           END-EVALUATE

           PERFORM MAIN-MENU.

       STOP RUN.
