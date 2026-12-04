# Usage: .\test-cancel-concurrent.ps1
# Fires 2 cancel requests at the SAME order at the SAME time.
# Requires Thread.sleep(2000) temporarily added inside OrderServiceImpl.cancel,
# otherwise the second request just hits the idempotent branch and proves nothing.

$root = $PSScriptRoot
$props = Join-Path $root "src\main\resources\application.properties"
$hit = Select-String -Path $props -Pattern '^\s*spring\.datasource\.password\s*=' | Select-Object -First 1
if ($null -eq $hit) { Write-Host "password not found" -ForegroundColor Red; exit 1 }
$dbPass = ($hit.Line -split '=', 2)[1].Trim()

function Invoke-Sql {
    param([string]$Sql)
    $tmp = Join-Path $root "_tmp_query.sql"
    Set-Content -Path $tmp -Value $Sql -Encoding ASCII
    docker cp $tmp mysql-comment:/tmp/_q.sql 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host "docker cp failed" -ForegroundColor Red; return "" }
    $out = docker exec -e "MYSQL_PWD=$dbPass" mysql-comment mysql -uroot -N --default-character-set=utf8mb4 -e "source /tmp/_q.sql" 2>&1
    $code = $LASTEXITCODE
    Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    if ($code -ne 0) { Write-Host "SQL failed: $out" -ForegroundColor Red; return "" }
    return $out
}

$orderNo = (Invoke-Sql "select order_number from dewudb.``order`` where status='WAIT_BUYER_PAY' limit 1;" | Select-Object -First 1)
if ([string]::IsNullOrWhiteSpace($orderNo)) {
    Write-Host "No WAIT_BUYER_PAY order, creating one..." -ForegroundColor Yellow
    $pdId = (Invoke-Sql "select id from dewudb.product_detail limit 1;" | Select-Object -First 1)
    $uid = (Invoke-Sql "select id from dewudb.``user`` limit 1;" | Select-Object -First 1)
    if ([string]::IsNullOrWhiteSpace($pdId) -or [string]::IsNullOrWhiteSpace($uid)) {
        Write-Host "no product_detail or user row available" -ForegroundColor Red
        exit 1
    }
    $body = '{"productDetailId":"' + $pdId.Trim() + '","userId":"' + $uid.Trim() + '","totalPrice":100}'
    $resp = curl.exe -sS -X POST "http://localhost:8080/api/order/add" -H "Content-Type: application/json" -d $body
    $obj = $resp | ConvertFrom-Json
    $orderNo = $obj.data.orderNumber
    if ([string]::IsNullOrWhiteSpace($orderNo)) {
        Write-Host "create order failed: $resp" -ForegroundColor Red
        exit 1
    }
    Write-Host "created order: $orderNo" -ForegroundColor Yellow
}
$orderNo = $orderNo.Trim()

$url = "http://localhost:8080/api/order/cancel?orderNumber=$orderNo"
$cfg = Join-Path $root "_concurrent.txt"
@(
    ('url = "' + $url + '"')
    'request = "POST"'
    'next'
    ('url = "' + $url + '"')
    'request = "POST"'
) | Set-Content -Path $cfg -Encoding ASCII

Write-Host ""
Write-Host "order: $orderNo" -ForegroundColor Cyan
Write-Host "firing 2 concurrent cancel requests..." -ForegroundColor Cyan
Write-Host ""

curl.exe -sS --parallel --parallel-immediate -K $cfg -w "\n---\n"

Remove-Item $cfg -Force -ErrorAction SilentlyContinue

Write-Host ""
$final = (Invoke-Sql "select status from dewudb.``order`` where order_number='$orderNo';" | Select-Object -First 1)
Write-Host "final status in db: $final" -ForegroundColor Cyan
Write-Host "expected: TRADE_CLOSED" -ForegroundColor DarkGray
Write-Host ""
Write-Host "Now check logs/dw.log: two selectByOrderNumber, then one 'Updates: 1' and one 'Updates: 0'" -ForegroundColor DarkGray
