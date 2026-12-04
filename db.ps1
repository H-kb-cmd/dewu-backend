param(
    [Parameter(Mandatory = $true)][string]$File,
    [string]$Password = ""
)

# Usage: .\db.ps1 concurrency-test.sql
# Runs a .sql file inside the mysql container.
# Avoids three PowerShell traps: long-line wrapping, quote escaping, backtick escaping.
# Password is read from application.properties unless -Password is given.

$ErrorActionPreference = "Stop"

if (-not (Test-Path $File)) {
    Write-Host "File not found: $File" -ForegroundColor Red
    exit 1
}

if ([string]::IsNullOrWhiteSpace($Password)) {
    $props = Join-Path $PSScriptRoot "src\main\resources\application.properties"
    if (-not (Test-Path $props)) {
        Write-Host "application.properties not found: $props" -ForegroundColor Red
        exit 1
    }
    $hit = Select-String -Path $props -Pattern '^\s*spring\.datasource\.password\s*=' | Select-Object -First 1
    if ($null -eq $hit) {
        Write-Host "spring.datasource.password not found in application.properties" -ForegroundColor Red
        exit 1
    }
    $Password = ($hit.Line -split '=', 2)[1].Trim()
}

docker cp $File mysql-comment:/tmp/_run.sql | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "docker cp failed, check container mysql-comment" -ForegroundColor Red
    exit 1
}

docker exec mysql-comment mysql -uroot "-p$Password" --default-character-set=utf8mb4 -e "source /tmp/_run.sql"
