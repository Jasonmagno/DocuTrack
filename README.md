# DocuTrack
Document Compliance, Deficiency, and Resubmission Monitoring System

## Run the system

Requirements:
- Windows PowerShell 5.1 or newer
- Port 8080 available

From the DocuTrack directory, run:

```powershell
.\run.ps1
```

Then open `http://127.0.0.1:8080`.

The compiled COBOL API backend handles client, transaction, document, deficiency, and resubmission records in COBOL-compatible line-sequential data files:
- `data/clients.dat`
- `data/transactions.dat`
- `data/documents.dat`
- `data/deficiencies.dat`
- `data/resubmissions.dat`
- `data/attachments.dat`

PowerShell provides the HTTP bridge and serves the web frontend. The attachment binary/filesystem feature is still managed by the HTTP layer. Uploaded files are stored in `uploads/` and are downloadable through the document checklist. The maximum attachment size is 10 MB.

The frontend supports client, transaction, document, deficiency, and resubmission workflows. Dashboard and report totals update from stored records.

## Login

- Administrator: `Jason Cobol` / `admin123`
- Staff: `staff` / `staff123`
- Viewer: `viewer` / `viewer123`

## Test

```powershell
.\test.ps1
```
