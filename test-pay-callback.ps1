# Usage: .\test-pay-callback.ps1
# Fires 10 concurrent alipay callbacks at the SAME order.
# Expected: stock decreases by exactly 1, order becomes TRADE_PAID_SUCCESS.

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

$orderNo = (Invoke-Sql "select o.order_number from dewudb.``order`` o join dewudb.product_detail p on o.product_detail_id=p.id where o.status='WAIT_BUYER_PAY' and p.stock>0 limit 1;" | Select-Object -First 1)
if ([string]::IsNullOrWhiteSpace($orderNo)) {
    Write-Host "No payable order with stock, creating one..." -ForegroundColor Yellow
    $pdId = (Invoke-Sql "select id from dewudb.product_detail where stock>0 limit 1;" | Select-Object -First 1)
    $uid = (Invoke-Sql "select id from dewudb.``user`` limit 1;" | Select-Object -First 1)
    if ([string]::IsNullOrWhiteSpace($pdId) -or [string]::IsNullOrWhiteSpace($uid)) {
        Write-Host "no product_detail or user row" -ForegroundColor Red
        exit 1
    }
    $body = '{"productDetailId":"' + $pdId.Trim() + '","userId":"' + $uid.Trim() + '","totalPrice":100}'
    $bodyFile = Join-Path $root "_body.json"
    Set-Content -Path $bodyFile -Value $body -Encoding ASCII -NoNewline
    $resp = curl.exe -sS -X POST "http://localhost:8080/api/order/add" -H "Content-Type: application/json" -d "@$bodyFile"
    Remove-Item $bodyFile -Force -ErrorAction SilentlyContinue
    $obj = $resp | ConvertFrom-Json
    $orderNo = $obj.data.orderNumber
    if ([string]::IsNullOrWhiteSpace($orderNo)) {
        Write-Host "create order failed: $resp" -ForegroundColor Red
        exit 1
    }
    Write-Host "created order: $orderNo" -ForegroundColor Yellow
}
$orderNo = $orderNo.Trim()

$pdSql = "select product_detail_id from dewudb.``order`` where order_number='$orderNo';"
$pdId = (Invoke-Sql $pdSql | Select-Object -First 1)
$pdId = $pdId.Trim()

$stockSql = "select stock from dewudb.product_detail where id='$pdId';"
$before = (Invoke-Sql $stockSql | Select-Object -First 1)
$before = $before.Trim()
if ([string]::IsNullOrWhiteSpace($before)) { Write-Host "stock query failed" -ForegroundColor Red; exit 1 }
if ([int]$before -le 0) {
    Write-Host "product has no stock, cannot test idempotency" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "order      : $orderNo" -ForegroundColor Cyan
Write-Host "product    : $pdId" -ForegroundColor Cyan
Write-Host "stock BEFORE: $before" -ForegroundColor Cyan
Write-Host ""
Write-Host "firing 10 concurrent callbacks..." -ForegroundColor Cyan
Write-Host ""

$url = "http://localhost:8080/controller/pay/alipaycallback"
$cfg = Join-Path $root "_callbacks.txt"
$lines = @()
for ($i = 1; $i -le 10; $i++) {
    $lines += ('url = "' + $url + '"')
    $lines += ('data = "trade_status=TRADE_SUCCESS&out_trade_no=' + $orderNo + '"')
    if ($i -lt 10) { $lines += 'next' }
}
$lines | Set-Content -Path $cfg -Encoding ASCII

curl.exe -sS --parallel --parallel-immediate -K $cfg -o NUL -w "http %{http_code}`n"

Remove-Item $cfg -Force -ErrorAction SilentlyContinue

Start-Sleep -Seconds 1

$after = (Invoke-Sql $stockSql | Select-Object -First 1)
$after = $after.Trim()
$status = (Invoke-Sql "select status from dewudb.``order`` where order_number='$orderNo';" | Select-Object -First 1)
$status = $status.Trim()

Write-Host ""
Write-Host "stock BEFORE : $before" -ForegroundColor Cyan
Write-Host "stock AFTER  : $after" -ForegroundColor Cyan
Write-Host "order status : $status" -ForegroundColor Cyan
Write-Host ""

$expected = [int]$before - 1
if ([int]$after -eq $expected -and $status -eq 'TRADE_PAID_SUCCESS') {
    Write-Host "PASS: stock decreased by exactly 1" -ForegroundColor Green
} else {
    Write-Host "FAIL: expected stock $expected, got $after" -ForegroundColor Red
}
