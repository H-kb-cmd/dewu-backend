# 启动 dw 服务：先修正控制台编码，再启动 Spring Boot
# 用法：在项目根目录执行  .\run.ps1

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8   # 让控制台用 UTF-8 解码输出，中文日志不再乱码
$OutputEncoding = [System.Text.Encoding]::UTF8             # 同时修正 PowerShell 自身管道的编码

Write-Host "控制台编码已设为 UTF-8，日志中文将正常显示" -ForegroundColor Green

mvn spring-boot:run                                         # 启动 Spring Boot，占用当前窗口
