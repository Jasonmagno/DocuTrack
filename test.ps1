$ErrorActionPreference = "Stop"

$server = Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "$PSScriptRoot\server.ps1" -PassThru -WindowStyle Hidden
Start-Sleep -Seconds 2

try {
    $base = "http://127.0.0.1:8080"
    $login = Invoke-RestMethod "$base/api/login" -Method Post -ContentType "application/json" -Body '{"username":"Jason Cobol","password":"admin123"}'
    $headers = @{ Authorization = "Bearer $($login.token)" }

    $clientBody = @{
        name = "Test Company"
        contactPerson = "Test Person"
        contactNumber = "09170000000"
        email = "test@example.com"
        address = "Test Address"
    } | ConvertTo-Json
    $client = Invoke-RestMethod "$base/api/clients" -Method Post -Headers $headers -ContentType "application/json" -Body $clientBody

    $transactionBody = @{
        clientId = $client.id
        agency = "BIR"
        type = "Tax Filing"
        date = "2026-12-12"
        deadline = "2026-12-20"
        status = "PENDING"
    } | ConvertTo-Json
    $transaction = Invoke-RestMethod "$base/api/transactions" -Method Post -Headers $headers -ContentType "application/json" -Body $transactionBody

    $dashboard = Invoke-RestMethod "$base/api/dashboard" -Method Get
    if ($dashboard.total -lt 1) { throw "Dashboard did not record the transaction." }

    $csv = Invoke-WebRequest "$base/api/reports/transactions.csv" -UseBasicParsing
    if ($csv.StatusCode -ne 200) { throw "CSV report failed." }

    Write-Output "DocuTrack tests passed."
}
finally {
    Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
}
