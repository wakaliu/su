#Requires -Version 5.1
<#
.SYNOPSIS
  Apply the branding overlay and su release version to vendor/vscode/product.json.
#>
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$ProductPath = Join-Path $Root 'vendor/vscode/product.json'
$OverlayPath = Join-Path $Root 'branding/product.overlay.json'
$VersionPath = Join-Path $Root 'branding/version.json'

if (-not (Test-Path $ProductPath)) {
  throw "Missing $ProductPath — run bootstrap.ps1 first"
}
if (-not (Test-Path $OverlayPath)) {
  throw "Missing $OverlayPath"
}
if (-not (Test-Path $VersionPath)) {
  throw "Missing $VersionPath"
}

function ConvertTo-Hashtable($Object) {
  if ($null -eq $Object) { return $null }
  if ($Object -is [string] -or $Object -is [ValueType]) { return $Object }
  if ($Object -is [System.Collections.IDictionary]) {
    $h = @{}
    foreach ($k in $Object.Keys) { $h["$k"] = ConvertTo-Hashtable $Object[$k] }
    return $h
  }
  if ($Object -is [System.Management.Automation.PSCustomObject]) {
    $h = @{}
    foreach ($p in $Object.PSObject.Properties) {
      $h[$p.Name] = ConvertTo-Hashtable $p.Value
    }
    return $h
  }
  if ($Object -is [System.Collections.IEnumerable]) {
    $arr = [System.Collections.ArrayList]@()
    foreach ($item in $Object) { [void]$arr.Add((ConvertTo-Hashtable $item)) }
    return @($arr)
  }
  return $Object
}

function Merge-Hashtable([hashtable]$Target, [hashtable]$Source) {
  foreach ($key in $Source.Keys) {
    if ($Target.ContainsKey($key) -and $Target[$key] -is [hashtable] -and $Source[$key] -is [hashtable]) {
      Merge-Hashtable $Target[$key] $Source[$key]
    } else {
      $Target[$key] = $Source[$key]
    }
  }
}

Write-Host "==> apply branding overlay"
$product = ConvertTo-Hashtable (Get-Content -Raw -Encoding UTF8 $ProductPath | ConvertFrom-Json)
$overlay = ConvertTo-Hashtable (Get-Content -Raw -Encoding UTF8 $OverlayPath | ConvertFrom-Json)
Merge-Hashtable $product $overlay

$product['nameShort'] = 'su'
$product['nameLong'] = 'su'
$product['applicationName'] = 'su'
$product['win32DirName'] = 'su'
$product['win32NameVersion'] = 'su'
$product['win32RegValueName'] = 'su'
$product['win32AppUserModelId'] = 'Su.su'
$product['win32ShellNameShort'] = 'su'
$product['win32MutexName'] = 'su'
$product['win32TunnelMutex'] = 'su-tunnel'
$product['win32TunnelServiceMutex'] = 'su-tunnelservice'
# Distinct from Code - OSS so Inno user/system setups do not collide.
$product['win32x64UserAppId'] = '{{B4E8C2A1-7F3D-4A91-9E2C-6D5B8F0A1C3E}'
$product['win32x64AppId'] = '{{C5F9D3B2-8E4A-5B02-AF3D-7E6C9A1B2D4F}'
$product['win32arm64UserAppId'] = '{{D6A0E4C3-9F5B-6C13-B04E-8F7D0B2C3E5A}'
$product['win32arm64AppId'] = '{{E7B1F5D4-0A6C-7D24-C15F-9A8E1C3D4F6B}'
# OSS: skip MS Appx/context-menu Inno defs that need internal product fields.
$product['quality'] = 'oss'

# [su] Keep the display version separate from Code-OSS extension compatibility.
$version = (Get-Content -LiteralPath $VersionPath -Raw -Encoding UTF8 | ConvertFrom-Json).version
if ($version -isnot [string] -or [string]::IsNullOrWhiteSpace($version)) {
  throw "Expected a non-empty version string in $VersionPath"
}
$product['suVersion'] = $version.Trim()
$product['darwinBundleIdentifier'] = 'com.su.editor'
$product['darwinBundleDisplayName'] = 'su'
$product['darwinBundleName'] = 'su'
$product['linuxIconName'] = 'su'

$json = $product | ConvertTo-Json -Depth 100
[System.IO.File]::WriteAllText($ProductPath, $json)
Write-Host "==> branding applied -> $ProductPath"

# Replace Windows packaging icons when a custom pack is present.
$IconSrc = Join-Path $Root 'branding/icons/win32'
$IconDst = Join-Path $Root 'vendor/vscode/resources/win32'
if ((Test-Path (Join-Path $IconSrc 'code.ico')) -and (Test-Path $IconDst)) {
  Write-Host "==> apply win32 icons -> $IconDst"
  Copy-Item -Force (Join-Path $IconSrc 'code.ico') (Join-Path $IconDst 'code.ico')
  foreach ($name in @('code_150x150.png', 'code_70x70.png')) {
    $src = Join-Path $IconSrc $name
    if (Test-Path $src) {
      Copy-Item -Force $src (Join-Path $IconDst $name)
    }
  }
} elseif (-not (Test-Path (Join-Path $IconSrc 'code.ico'))) {
  Write-Host "==> skip win32 icons (missing branding/icons/win32/code.ico)"
} else {
  Write-Host "==> skip win32 icons (vendor resources/win32 missing)"
}

# Replace darwin packaging icons when a custom .icns is present (internal unsigned builds).
$DarwinIconSrc = Join-Path $Root 'branding/icons/darwin/code.icns'
$DarwinIconDstDir = Join-Path $Root 'vendor/vscode/resources/darwin'
if ((Test-Path $DarwinIconSrc) -and (Test-Path $DarwinIconDstDir)) {
  Write-Host "==> apply darwin icons -> $DarwinIconDstDir"
  Copy-Item -Force $DarwinIconSrc (Join-Path $DarwinIconDstDir 'code.icns')
} elseif (-not (Test-Path $DarwinIconSrc)) {
  Write-Host "==> skip darwin icons (missing branding/icons/darwin/code.icns)"
} else {
  Write-Host "==> skip darwin icons (vendor resources/darwin missing)"
}
