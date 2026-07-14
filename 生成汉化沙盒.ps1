# 功能描述：从用户本机的 Docker Desktop 官方安装目录复制前端，并在隔离副本中生成汉化。
# 版本：1.0.0

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$uninstallKey = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Docker Desktop"
$resultRoot = Join-Path $PSScriptRoot "生成结果"
$targetFrontend = Join-Path $resultRoot "frontend"
$asarCommand = Join-Path $PSScriptRoot "node_modules\.bin\asar.cmd"
$translator = Join-Path $PSScriptRoot "ddcs.py"
$validator = Join-Path $PSScriptRoot "validate-translation-integrity.js"

if (-not (Test-Path -LiteralPath $asarCommand -PathType Leaf)) {
    throw "未找到本地 asar。请先在本目录运行 npm ci --ignore-scripts。"
}
if (-not (Test-Path -LiteralPath $translator -PathType Leaf)) {
    throw "未找到汉化入口：$translator"
}
if (Test-Path -LiteralPath $resultRoot) {
    throw "生成结果目录已存在。为防止覆盖，请先自行确认并改名保存：$resultRoot"
}

$installLocation = (Get-ItemProperty -LiteralPath $uninstallKey -Name InstallLocation).InstallLocation
$sourceFrontend = Join-Path $installLocation "frontend"
$sourceAsar = Join-Path $sourceFrontend "resources\app.asar"
$sourceExe = Join-Path $sourceFrontend "Docker Desktop.exe"
if (-not (Test-Path -LiteralPath $sourceAsar -PathType Leaf)) {
    throw "未找到 Docker Desktop 官方 app.asar：$sourceAsar"
}
if (-not (Test-Path -LiteralPath $sourceExe -PathType Leaf)) {
    throw "未找到 Docker Desktop 官方前端程序：$sourceExe"
}

# 只允许把生成结果写入当前源码目录的子目录。
$resolvedRoot = [IO.Path]::GetFullPath($PSScriptRoot)
$resolvedTarget = [IO.Path]::GetFullPath($targetFrontend)
if (-not $resolvedTarget.StartsWith($resolvedRoot, [StringComparison]::OrdinalIgnoreCase)) {
    throw "生成目录超出源码目录：$resolvedTarget"
}

New-Item -ItemType Directory -Path $targetFrontend -Force | Out-Null
robocopy $sourceFrontend $targetFrontend /E /R:1 /W:1 /NFL /NDL /NJH /NJS /NP
$robocopyExitCode = $LASTEXITCODE
if ($robocopyExitCode -ge 8) {
    throw "复制 Docker Desktop 官方前端失败，robocopy 退出码：$robocopyExitCode"
}

# 汉化过程仅修改生成结果副本，不修改 Docker Desktop 正式安装目录。
& python $translator --resource_path (Join-Path $targetFrontend "resources")
if ($LASTEXITCODE -ne 0) {
    throw "汉化脚本执行失败，退出码：$LASTEXITCODE"
}

& node $validator `
    (Join-Path $targetFrontend "resources\app.asar") `
    (Join-Path $targetFrontend "Docker Desktop.exe")
if ($LASTEXITCODE -ne 0) {
    throw "ASAR 与 EXE 完整性校验失败。"
}

Write-Output "GENERATE_STATUS=SUCCESS"
Write-Output "RESULT=$targetFrontend"
Write-Output "说明：生成结果包含 Docker 官方文件，只能用于你自己的本机验证，不要上传到开源仓库。"
