[CmdletBinding()]
param(
    [int]$Port = 8080
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$frontend = Join-Path $root "frontend"
$dataDir = Join-Path $root "data"
$uploadsDir = Join-Path $root "uploads"
$cobolBackend = Join-Path $root "cobol\api_backend.exe"
$sessions = @{}
$users = @{
    "Jason Cobol" = @{ password = "admin123"; role = "admin" }
    "staff" = @{ password = "staff123"; role = "staff" }
    "viewer" = @{ password = "viewer123"; role = "viewer" }
}

if (-not (Test-Path $dataDir)) {
    New-Item -ItemType Directory -Path $dataDir | Out-Null
}
if (-not (Test-Path $uploadsDir)) {
    New-Item -ItemType Directory -Path $uploadsDir | Out-Null
}

function Normalize-DataFiles {
    Get-ChildItem -LiteralPath $dataDir -Filter "*.dat" -File -ErrorAction SilentlyContinue | ForEach-Object {
        $text = [System.IO.File]::ReadAllText($_.FullName)
        $text = $text.TrimStart([char]0xFEFF)
        $lines = @($text -split "`r?`n" |
            ForEach-Object { $_.TrimEnd("`r", "`n") } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        [System.IO.File]::WriteAllLines($_.FullName, $lines, [System.Text.UTF8Encoding]::new($false))
    }
}

Normalize-DataFiles

function Get-JsonBody {
    param($Request)

    $reader = New-Object System.IO.StreamReader($Request.InputStream, $Request.ContentEncoding)
    $text = $reader.ReadToEnd()
    $reader.Close()

    if ([string]::IsNullOrWhiteSpace($text)) {
        return $null
    }

    return $text | ConvertFrom-Json
}

function Send-Json {
    param($Response, $Value, [int]$StatusCode = 200)

    if ($null -eq $Value) {
        $Value = @()
    }

    $json = ConvertTo-Json -InputObject $Value -Depth 8
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $Response.StatusCode = $StatusCode
    $Response.ContentType = "application/json; charset=utf-8"
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
}

function Pad-Field {
    param([string]$Value, [int]$Length)

    if ($null -eq $Value) {
        $Value = ""
    }

    if ($Value.Length -gt $Length) {
        return $Value.Substring(0, $Length)
    }

    return $Value.PadRight($Length)
}

function Read-DataFile {
    param([string]$Path)

    if (-not (Test-Path $Path)) {
        return @()
    }

    return [System.IO.File]::ReadAllLines($Path)
}

function Invoke-CobolBackend {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)

    if (-not (Test-Path $cobolBackend -PathType Leaf)) {
        throw "COBOL backend executable is missing. Compile cobol/api_backend.cbl with cobc."
    }

    Push-Location $root
    try {
        $output = & $cobolBackend @Arguments
        if ($LASTEXITCODE -ne 0) {
            throw "COBOL backend operation failed."
        }
    }
    finally {
        Pop-Location
    }

    return @($output)
}

function Get-NextId {
    param([string[]]$Rows, [string]$Prefix, [int]$FieldLength)

    $maximum = 0
    foreach ($row in $Rows) {
        if ($row.Length -lt $FieldLength) {
            continue
        }

        $id = $row.Substring(0, $FieldLength).Trim()
        if ($id -match "^$Prefix-(\d+)$") {
            $maximum = [Math]::Max($maximum, [int]$Matches[1])
        }
    }

    return "$Prefix-{0:D3}" -f ($maximum + 1)
}

function Test-Authorized {
    param($Request, [string]$RequiredRole = "viewer")

    $token = $Request.Headers["Authorization"]
    if ($token -and $token.StartsWith("Bearer ")) {
        $token = $token.Substring(7)
    }

    $session = $sessions[$token]
    if ($null -eq $session) {
        return $false
    }

    if ($RequiredRole -eq "admin") {
        return $session.role -eq "admin"
    }
    if ($RequiredRole -eq "staff") {
        return $session.role -in @("admin", "staff")
    }
    return $true
}

function Rewrite-Record {
    param([string]$Path, [string]$Id, [string]$Record)

    $lines = Read-DataFile $Path
    $remaining = @($lines | Where-Object {
        $trimmed = $_.Trim().TrimStart([char]0xFEFF)
        if ($trimmed.Length -eq 0) { return $false }
        $lineId = $trimmed.Substring(0, [Math]::Min(10, $trimmed.Length)).Trim()
        $lineId -ne $Id
    })
    if ($null -ne $Record) {
        $remaining += $Record
    }
    [System.IO.File]::WriteAllLines($Path, $remaining, [System.Text.UTF8Encoding]::new($false))
}

function Send-Csv {
    param($Response, $Rows, [string]$FileName)

    $csv = $Rows | ConvertTo-Csv -NoTypeInformation
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($csv -join [Environment]::NewLine)
    $Response.StatusCode = 200
    $Response.ContentType = "text/csv; charset=utf-8"
    $Response.AddHeader("Content-Disposition", "attachment; filename=`"$FileName`"")
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
}

function Get-Clients {
    $result = @()
    foreach ($line in Invoke-CobolBackend @("clients-list")) {
        $fields = $line.Split('|')
        if ($fields.Count -eq 6) {
            $result += [PSCustomObject]@{
                id = $fields[0]
                name = $fields[1]
                contactPerson = $fields[2]
                contactNumber = $fields[3]
                email = $fields[4]
                address = $fields[5]
            }
        }
    }
    return $result
}

function Get-Transactions {
    $result = @()
    foreach ($line in Invoke-CobolBackend @("transactions-list")) {
        $fields = $line.Split('|')
        if ($fields.Count -eq 7) {
            if ($fields[0] -notmatch "^TR-\d+$") {
                continue
            }
            $result += [PSCustomObject]@{
                id = $fields[0]
                clientId = $fields[1]
                agency = $fields[2]
                type = $fields[3]
                date = $fields[4]
                deadline = $fields[5]
                status = $fields[6]
            }
        }
    }
    return $result
}

function Get-Documents {
    $result = @()
    foreach ($line in Invoke-CobolBackend @("documents-list")) {
        $fields = $line.Split('|')
        if ($fields.Count -eq 5) {
            $result += [PSCustomObject]@{
                id = $fields[0]
                transactionId = $fields[1]
                name = $fields[2]
                submittedDate = $fields[3]
                status = $fields[4]
            }
        }
    }
    return $result
}

function Get-Deficiencies {
    $result = @()
    foreach ($line in Invoke-CobolBackend @("deficiencies-list")) {
        $fields = $line.Split('|')
        if ($fields.Count -eq 5) {
            $result += [PSCustomObject]@{
                id = $fields[0]
                transactionId = $fields[1]
                reason = $fields[2]
                date = $fields[3]
                status = $fields[4]
            }
        }
    }
    return $result
}

function Get-Resubmissions {
    $result = @()
    foreach ($line in Invoke-CobolBackend @("resubmissions-list")) {
        $fields = $line.Split('|')
        if ($fields.Count -eq 5) {
            $result += [PSCustomObject]@{
                id = $fields[0]
                transactionId = $fields[1]
                submittedDate = $fields[2]
                remarks = $fields[3]
                status = $fields[4]
            }
        }
    }
    return $result
}

function Get-Attachments {
    $path = Join-Path $dataDir "attachments.dat"
    $result = @()

    foreach ($line in Read-DataFile $path) {
        if ($line.Length -lt 280) {
            continue
        }

        $result += [PSCustomObject]@{
            id = $line.Substring(0, 10).Trim()
            documentId = $line.Substring(10, 10).Trim()
            fileName = $line.Substring(20, 100).Trim()
            storedName = $line.Substring(120, 100).Trim()
            mimeType = $line.Substring(220, 50).Trim()
            uploadedDate = $line.Substring(270, 10).Trim()
        }
    }

    return $result
}

$prefix = "http://127.0.0.1:$Port/"
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($prefix)
$listener.Start()
Write-Host "DocuTrack is running at $prefix"

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $request = $context.Request
        $response = $context.Response

        try {
            $path = $request.Url.AbsolutePath

            if ($request.HttpMethod -eq "POST" -and $path -eq "/api/login") {
                $body = Get-JsonBody $request
                $user = $users[[string]$body.username]
                if ($null -eq $user -or [string]$body.password -ne $user.password) {
                    Send-Json $response ([PSCustomObject]@{ error = "Invalid username or password." }) 401
                }
                else {
                    $token = [Guid]::NewGuid().ToString("N")
                    $sessions[$token] = @{ username = [string]$body.username; role = $user.role }
                    Send-Json $response ([PSCustomObject]@{
                        token = $token
                        username = [string]$body.username
                        role = $user.role
                    })
                }
            }
            elseif ($request.HttpMethod -eq "POST" -and $path -eq "/api/logout") {
                $token = $request.Headers["Authorization"]
                if ($token -and $token.StartsWith("Bearer ")) {
                    $sessions.Remove($token.Substring(7))
                }
                Send-Json $response ([PSCustomObject]@{ ok = $true })
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/backup") {
                if (-not (Test-Authorized $request "admin")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Administrator access required." }) 403
                }
                else {
                    $backupDir = Join-Path $root "backups"
                    if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir | Out-Null }
                    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
                    $archive = Join-Path $backupDir "docutrack-$stamp.zip"
                    $backupSource = @(
                        Get-ChildItem $dataDir -Filter "*.dat" -ErrorAction SilentlyContinue
                        Get-ChildItem $uploadsDir -File -ErrorAction SilentlyContinue
                    ) | Select-Object -ExpandProperty FullName
                    if ($backupSource.Count -eq 0) {
                        [System.IO.File]::WriteAllText((Join-Path $root "empty-backup.txt"), "")
                        $backupSource = @((Join-Path $root "empty-backup.txt"))
                    }
                    if (Test-Path $archive) { Remove-Item $archive -Force }
                    Compress-Archive -Path $backupSource -DestinationPath $archive -CompressionLevel Optimal
                    $bytes = [System.IO.File]::ReadAllBytes($archive)
                    $response.StatusCode = 200
                    $response.ContentType = "application/zip"
                    $response.AddHeader("Content-Disposition", "attachment; filename=`"docutrack-$stamp.zip`"")
                    $response.ContentLength64 = $bytes.Length
                    $response.OutputStream.Write($bytes, 0, $bytes.Length)
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/reports/transactions.csv") {
                Send-Csv $response @(Get-Transactions) "transactions.csv"
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/alerts") {
                $transactions = @(Get-Transactions)
                $today = Get-Date
                $overdue = @($transactions | Where-Object {
                    $_.status -notmatch "COMPLETE|COMPLETED" -and
                    $_.deadline -match "^\d{4}-\d{2}-\d{2}$" -and
                    [datetime]::Parse($_.deadline) -lt $today
                })
                Send-Json $response ([PSCustomObject]@{
                    count = $overdue.Count
                    overdue = $overdue
                })
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/clients") {
                Send-Json $response @(Get-Clients)
            }
            elseif ($request.HttpMethod -eq "POST" -and $path -eq "/api/clients") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                } else {
                $body = Get-JsonBody $request
                $output = Invoke-CobolBackend @(
                    "clients-add",
                    [string]$body.name,
                    [string]$body.contactPerson,
                    [string]$body.contactNumber,
                    [string]$body.email,
                    [string]$body.address
                )
                $outputText = $output -join ""
                $id = $outputText.Split('|')[0]
                Send-Json $response ([PSCustomObject]@{
                    id = $id
                    name = $body.name
                    contactPerson = $body.contactPerson
                    contactNumber = $body.contactNumber
                    email = $body.email
                    address = $body.address
                }) 201
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/transactions") {
                Send-Json $response @(Get-Transactions)
            }
            elseif ($request.HttpMethod -eq "POST" -and $path -eq "/api/transactions") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                } else {
                $body = Get-JsonBody $request
                $status = if ([string]::IsNullOrWhiteSpace($body.status)) { "PENDING" } else { $body.status.ToUpper() }
                $output = Invoke-CobolBackend @(
                    "transactions-add",
                    [string]$body.clientId,
                    [string]$body.agency,
                    [string]$body.type,
                    [string]$body.date,
                    [string]$body.deadline,
                    $status
                )
                $outputText = $output -join ""
                $id = $outputText.Split('|')[0]
                Send-Json $response ([PSCustomObject]@{
                    id = $id
                    clientId = $body.clientId
                    agency = $body.agency
                    type = $body.type
                    date = $body.date
                    deadline = $body.deadline
                    status = $status
                }) 201
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/documents") {
                Send-Json $response @(Get-Documents)
            }
            elseif ($request.HttpMethod -eq "POST" -and $path -eq "/api/documents") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                } else {
                $body = Get-JsonBody $request
                $status = if ([string]::IsNullOrWhiteSpace($body.status)) { "PENDING" } else { $body.status.ToUpper() }
                $output = Invoke-CobolBackend @(
                    "documents-add",
                    [string]$body.transactionId,
                    [string]$body.name,
                    [string]$body.submittedDate,
                    $status
                )
                $outputText = $output -join ""
                $id = $outputText.Split('|')[0]
                Send-Json $response ([PSCustomObject]@{
                    id = $id
                    transactionId = $body.transactionId
                    name = $body.name
                    submittedDate = $body.submittedDate
                    status = $status
                }) 201
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/attachments") {
                Send-Json $response @(Get-Attachments)
            }
            elseif ($request.HttpMethod -eq "POST" -and $path -eq "/api/attachments") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                } else {
                $body = Get-JsonBody $request
                if ([string]::IsNullOrWhiteSpace($body.documentId) -or
                    [string]::IsNullOrWhiteSpace($body.fileName) -or
                    [string]::IsNullOrWhiteSpace($body.fileContent)) {
                    throw "Document ID, file name, and file content are required."
                }

                $base64Length = $body.fileContent.Length
                if ($base64Length -gt 14000000) {
                    throw "Attachment exceeds the 10 MB upload limit."
                }

                $fileName = [System.IO.Path]::GetFileName($body.fileName)
                $extension = [System.IO.Path]::GetExtension($fileName)
                $storedName = ([Guid]::NewGuid().ToString("N") + $extension)
                $storedPath = Join-Path $uploadsDir $storedName
                $bytes = [Convert]::FromBase64String($body.fileContent)
                [System.IO.File]::WriteAllBytes($storedPath, $bytes)

                $file = Join-Path $dataDir "attachments.dat"
                $rows = Read-DataFile $file
                $id = Get-NextId $rows "ATT" 10
                $uploadedDate = (Get-Date).ToString("yyyy-MM-dd")
                $mimeType = if ([string]::IsNullOrWhiteSpace($body.mimeType)) { "application/octet-stream" } else { $body.mimeType }

                $record = (
                    (Pad-Field $id 10) +
                    (Pad-Field $body.documentId 10) +
                    (Pad-Field $fileName 100) +
                    (Pad-Field $storedName 100) +
                    (Pad-Field $mimeType 50) +
                    (Pad-Field $uploadedDate 10)
                )

                [System.IO.File]::AppendAllText($file, $record + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
                Send-Json $response ([PSCustomObject]@{
                    id = $id
                    documentId = $body.documentId
                    fileName = $fileName
                    storedName = $storedName
                    mimeType = $mimeType
                    uploadedDate = $uploadedDate
                }) 201
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -match "^/api/attachments/([^/]+)/download$") {
                $attachmentId = $Matches[1]
                $attachment = @(Get-Attachments | Where-Object { $_.id -eq $attachmentId } | Select-Object -First 1)
                if ($attachment.Count -eq 0) {
                    $response.StatusCode = 404
                }
                else {
                    $storedPath = Join-Path $uploadsDir $attachment[0].storedName
                    if (-not (Test-Path $storedPath -PathType Leaf)) {
                        $response.StatusCode = 404
                    }
                    else {
                        $bytes = [System.IO.File]::ReadAllBytes($storedPath)
                        $response.StatusCode = 200
                        $response.ContentType = $attachment[0].mimeType
                        $response.AddHeader("Content-Disposition", "attachment; filename*=UTF-8''" + [Uri]::EscapeDataString($attachment[0].fileName))
                        $response.ContentLength64 = $bytes.Length
                        $response.OutputStream.Write($bytes, 0, $bytes.Length)
                    }
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/deficiencies") {
                Send-Json $response @(Get-Deficiencies)
            }
            elseif ($request.HttpMethod -eq "POST" -and $path -eq "/api/deficiencies") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                } else {
                $body = Get-JsonBody $request
                $status = if ([string]::IsNullOrWhiteSpace($body.status)) { "OPEN" } else { $body.status.ToUpper() }
                $output = Invoke-CobolBackend @(
                    "deficiencies-add",
                    [string]$body.transactionId,
                    [string]$body.reason,
                    [string]$body.date,
                    $status
                )
                $outputText = $output -join ""
                $id = $outputText.Split('|')[0]
                Send-Json $response ([PSCustomObject]@{
                    id = $id
                    transactionId = $body.transactionId
                    reason = $body.reason
                    date = $body.date
                    status = $status
                }) 201
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/resubmissions") {
                Send-Json $response @(Get-Resubmissions)
            }
            elseif ($request.HttpMethod -eq "POST" -and $path -eq "/api/resubmissions") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                } else {
                $body = Get-JsonBody $request
                $status = if ([string]::IsNullOrWhiteSpace($body.status)) { "SUBMITTED" } else { $body.status.ToUpper() }
                $output = Invoke-CobolBackend @(
                    "resubmissions-add",
                    [string]$body.transactionId,
                    [string]$body.submittedDate,
                    [string]$body.remarks,
                    $status
                )
                $outputText = $output -join ""
                $id = $outputText.Split('|')[0]
                Send-Json $response ([PSCustomObject]@{
                    id = $id
                    transactionId = $body.transactionId
                    submittedDate = $body.submittedDate
                    remarks = $body.remarks
                    status = $status
                }) 201
                }
            }
            elseif ($request.HttpMethod -match "^(PUT|DELETE)$" -and $path -match "^/api/(clients|transactions|documents|deficiencies|resubmissions)/([^/]+)$") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                }
                else {
                    $entity = $Matches[1]
                    $id = $Matches[2]
                    $body = if ($request.HttpMethod -eq "PUT") { Get-JsonBody $request } else { $null }
                    $file = Join-Path $dataDir "$entity.dat"
                    if (-not (Test-Path $file)) {
                        Send-Json $response ([PSCustomObject]@{ error = "Record not found." }) 404
                    }
                    else {
                        $record = $null
                        if ($request.HttpMethod -eq "PUT") {
                            switch ($entity) {
                                "clients" {
                                    $record = (Pad-Field $id 10) + (Pad-Field $body.name 50) + (Pad-Field $body.contactPerson 50) + (Pad-Field $body.contactNumber 15) + (Pad-Field $body.email 50) + (Pad-Field $body.address 55)
                                }
                                "transactions" {
                                    $record = (Pad-Field $id 10) + (Pad-Field $body.clientId 10) + (Pad-Field $body.agency 15) + (Pad-Field $body.type 40) + (Pad-Field $body.date 10) + (Pad-Field $body.deadline 10) + (Pad-Field $body.status 15)
                                }
                                "documents" {
                                    $record = (Pad-Field $id 10) + (Pad-Field $body.transactionId 10) + (Pad-Field $body.name 50) + (Pad-Field $body.submittedDate 10) + (Pad-Field $body.status 15)
                                }
                                "deficiencies" {
                                    $record = (Pad-Field $id 10) + (Pad-Field $body.transactionId 10) + (Pad-Field $body.reason 50) + (Pad-Field $body.date 10) + (Pad-Field $body.status 15)
                                }
                                "resubmissions" {
                                    $record = (Pad-Field $id 10) + (Pad-Field $body.transactionId 10) + (Pad-Field $body.submittedDate 10) + (Pad-Field $body.remarks 50) + (Pad-Field $body.status 15)
                                }
                            }
                        }
                        Rewrite-Record $file $id $record
                        Send-Json $response ([PSCustomObject]@{ ok = $true; id = $id })
                    }
                }
            }
            elseif ($request.HttpMethod -eq "DELETE" -and $path -match "^/api/attachments/([^/]+)$") {
                if (-not (Test-Authorized $request "staff")) {
                    Send-Json $response ([PSCustomObject]@{ error = "Staff or administrator access required." }) 403
                }
                else {
                    $attachmentId = $Matches[1]
                    $attachment = @(Get-Attachments | Where-Object { $_.id -eq $attachmentId })
                    if ($attachment.Count -eq 0) {
                        Send-Json $response ([PSCustomObject]@{ error = "Attachment not found." }) 404
                    }
                    else {
                        $storedPath = Join-Path $uploadsDir $attachment[0].storedName
                        if (Test-Path $storedPath) { Remove-Item $storedPath -Force }
                        Rewrite-Record (Join-Path $dataDir "attachments.dat") $attachmentId $null
                        Send-Json $response ([PSCustomObject]@{ ok = $true })
                    }
                }
            }
            elseif ($request.HttpMethod -eq "GET" -and $path -eq "/api/dashboard") {
                $transactions = @(Get-Transactions)
                $documents = @(Get-Documents)
                $deficiencies = @(Get-Deficiencies)
                $resubmissions = @(Get-Resubmissions)
                $today = Get-Date
                $completed = @($transactions | Where-Object { $_.status -match "COMPLETE|COMPLETED" }).Count
                $overdue = @($transactions | Where-Object {
                    $_.status -notmatch "COMPLETE|COMPLETED" -and
                    $_.deadline -match "^\d{4}-\d{2}-\d{2}$" -and
                    [datetime]::Parse($_.deadline) -lt $today
                }).Count
                $openDeficiencies = @($deficiencies | Where-Object { $_.status -notmatch "RESOLVED|CLOSED" }).Count

                Send-Json $response ([PSCustomObject]@{
                    total = $transactions.Count
                    completed = $completed
                    incomplete = $transactions.Count - $completed - $overdue
                    overdue = $overdue
                    documents = $documents.Count
                    deficiencies = $openDeficiencies
                    resubmissions = $resubmissions.Count
                    recent = @($transactions | Select-Object -Last 5)
                })
            }
            elseif ($request.HttpMethod -eq "GET") {
                $relative = $path.TrimStart("/")
                if ([string]::IsNullOrWhiteSpace($relative)) {
                    $relative = "index.html"
                }

                $filePath = Join-Path $frontend $relative.Replace("/", "\")
                $allowed = [System.IO.Path]::GetFullPath($filePath).StartsWith([System.IO.Path]::GetFullPath($frontend), [System.StringComparison]::OrdinalIgnoreCase)

                if ($allowed -and (Test-Path $filePath -PathType Leaf)) {
                    $bytes = [System.IO.File]::ReadAllBytes($filePath)
                    $extension = [System.IO.Path]::GetExtension($filePath).ToLowerInvariant()
                    $types = @{
                        ".html" = "text/html; charset=utf-8"
                        ".css" = "text/css; charset=utf-8"
                        ".js" = "application/javascript; charset=utf-8"
                        ".png" = "image/png"
                        ".jpg" = "image/jpeg"
                        ".svg" = "image/svg+xml"
                    }
                    $response.ContentType = if ($types.ContainsKey($extension)) { $types[$extension] } else { "application/octet-stream" }
                    $response.StatusCode = 200
                    $response.ContentLength64 = $bytes.Length
                    $response.OutputStream.Write($bytes, 0, $bytes.Length)
                }
                else {
                    $response.StatusCode = 404
                    $bytes = [System.Text.Encoding]::UTF8.GetBytes("Not found")
                    $response.OutputStream.Write($bytes, 0, $bytes.Length)
                }
            }
            else {
                $response.StatusCode = 405
            }
        }
        catch {
            $response.StatusCode = 500
            Send-Json $response ([PSCustomObject]@{ error = $_.Exception.Message })
        }
        finally {
            $response.OutputStream.Close()
        }
    }
}
finally {
    $listener.Stop()
    $listener.Close()
}
