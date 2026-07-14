# 功能描述：检查开源目录是否误包含 Docker 二进制、本机路径或常见密钥格式。
# 版本：1.0.0

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$excludedDirectories = @(
    ".git",
    "node_modules",
    "__pycache__",
    ".pytest_cache",
    "生成结果",
    "app",
    "app.asar.unpacked",
    "app-backup.asar.unpacked"
)
$forbiddenExtensions = @(
    ".exe",
    ".dll",
    ".node",
    ".asar",
    ".dmg",
    ".deb",
    ".iso",
    ".vhd",
    ".vhdx",
    ".zip",
    ".7z",
    ".tar",
    ".gz"
)
$textExtensions = @(".py", ".js", ".json", ".ps1", ".txt", ".md", ".yml", ".yaml")
$forbiddenTextPatterns = @(
    "(?i)[A-Z]:\\\\Users\\\\[^\\\\\r\n]+",
    "[A-Za-z]:\\\\[0-9]{4}\\.\d{1,2}\\.\d{1,2}\\\\",
    "D:\\Docker\\DockerDesktop",
    "AKIA[0-9A-Z]{16}",
    "sk-[A-Za-z0-9_-]{20,}",
    "gh[pousr]_[A-Za-z0-9]{20,}"
)

function Test-IsExcluded {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $relativePath = $Path.Substring($PSScriptRoot.Length).TrimStart("\")
    $segments = $relativePath -split "\\"
    return @($segments | Where-Object { $excludedDirectories -contains $_ }).Count -gt 0
}

$files = Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -Force -File |
    Where-Object { -not (Test-IsExcluded -Path $_.FullName) }
$problems = New-Object System.Collections.Generic.List[string]

foreach ($file in $files) {
    if ($forbiddenExtensions -contains $file.Extension.ToLowerInvariant()) {
        $problems.Add("禁止公开的二进制或归档文件：$($file.FullName)")
    }
    if ($file.Length -gt 2MB) {
        $problems.Add("超过 2 MB 的异常大文件：$($file.FullName)")
    }
    if ($textExtensions -contains $file.Extension.ToLowerInvariant()) {
        $content = [IO.File]::ReadAllText($file.FullName)
        foreach ($pattern in $forbiddenTextPatterns) {
            if ($content -match $pattern) {
                $problems.Add("发现本机路径或疑似密钥，文件：$($file.FullName)，规则：$pattern")
            }
        }
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot "LICENSE") -PathType Leaf)) {
    $problems.Add("缺少 GPLv3 LICENSE 文件。")
}

if ($problems.Count -gt 0) {
    $problems | ForEach-Object { Write-Error $_ }
    throw "发布前检查失败，共发现 $($problems.Count) 个问题。"
}

Write-Output "PUBLICATION_CHECK=PASS"
Write-Output "SCANNED_FILE_COUNT=$($files.Count)"
