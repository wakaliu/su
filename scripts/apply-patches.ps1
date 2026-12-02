#Requires -Version 5.1
<#
.SYNOPSIS
  Apply su patches under patches/ onto vendor/vscode (idempotent).
#>
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Vendor = Join-Path $Root 'vendor/vscode'

if (-not (Test-Path (Join-Path $Vendor '.git'))) {
  throw "vendor/vscode missing; run .\scripts\bootstrap.ps1 first"
}

function Set-FileUtf8NoBom {
  param([string]$Path, [string]$Content)
  $utf8 = New-Object System.Text.UTF8Encoding $false
  [System.IO.File]::WriteAllText($Path, $Content, $utf8)
}

# --- 0001: skip Copilot ripgrep shim when Copilot is not packaged (OSS) ---
$copilotTs = Join-Path $Vendor 'build/lib/copilot.ts'
if (-not (Test-Path $copilotTs)) {
  throw "Expected upstream file missing: $copilotTs"
}

$copilotContent = [System.IO.File]::ReadAllText($copilotTs)
$suMarker = '// [su] OSS builds omit Microsoft Copilot'
if ($copilotContent.Contains($suMarker)) {
  Write-Host "==> patch 0001-skip-copilot-shim already applied"
} else {
  # Match the throw branch in prepareBuiltInCopilotRipgrepShim (vscode 1.136.1).
  $pattern = '(?m)(\tif \(!fs\.existsSync\(copilotSdkBase\)\) \{\r?\n\t\t)throw new Error\(`\[prepareBuiltInCopilotRipgrepShim\] Copilot SDK directory not found at \$\{copilotSdkBase\}`\);(\r?\n\t\})'
  if ($copilotContent -notmatch $pattern) {
    throw "Patch 0001 failed: could not locate prepareBuiltInCopilotRipgrepShim throw in $copilotTs"
  }
  $nl = if ($copilotContent -match "`r`n") { "`r`n" } else { "`n" }
  $tab = "`t"
  # .NET Regex.Replace: $$ => literal $; ${1}/${2} are groups.
  # Desired TS source: console.log(`... ${copilotSdkBase}`);
  $skipLog = $tab + $tab + 'console.log(`[prepareBuiltInCopilotRipgrepShim] skip: Copilot SDK not found at $${copilotSdkBase}`);'
  $skipReturn = $tab + $tab + 'return;'
  $replacement = (
    '${1}' +
    '// [su] OSS builds omit Microsoft Copilot; packaging must not fail when it is absent.' + $nl +
    $skipLog + $nl +
    $skipReturn +
    '${2}'
  )
  $copilotContent = [regex]::Replace($copilotContent, $pattern, $replacement, 1)
  if (-not $copilotContent.Contains($suMarker)) {
    throw "Patch 0001 failed: marker missing after replace"
  }
  if ($copilotContent -notmatch 'skip: Copilot SDK not found at \$\{copilotSdkBase\}') {
    throw "Patch 0001 failed: template literal ${copilotSdkBase} mangled after replace"
  }
  Set-FileUtf8NoBom -Path $copilotTs -Content $copilotContent
  Write-Host "==> applied patch 0001-skip-copilot-shim -> build/lib/copilot.ts"
}

# --- 0002: tolerate tsgo (TS7 native preview) crash on Windows CI (exit != 0 but 0 error lines) ---
$tsgoTs = Join-Path $Vendor 'build/lib/tsgo.ts'
if (-not (Test-Path $tsgoTs)) {
  throw "Expected upstream file missing: $tsgoTs"
}

$tsgoContent = [System.IO.File]::ReadAllText($tsgoTs)
$suTsgoMarker = '// [su] tsgo (TS7 native preview) can crash on Windows CI with a'
if ($tsgoContent.Contains($suTsgoMarker)) {
  Write-Host "==> patch 0002-tsgo-exit2-tolerance already applied"
} else {
  # Match the single reject line in spawnTsgo exit handler (vscode 1.136.1) and
  # replace it with a guarded downgrade: non-zero exit with 0 "error X:" lines
  # becomes a warning; genuine type errors still reject.
  $pattern = '(?m)^\t\t\t\treject\(new Error\(`tsgo exited with code \$\{code \?\? ''unknown''\}`\)\);'
  if ($tsgoContent -notmatch $pattern) {
    throw "Patch 0002 failed: could not locate reject line in $tsgoTs"
  }
  # $nl/$tab via ternary-free form for PS 5.1 + 7 compatibility
  if ($tsgoContent -match "`r`n") { $nl = "`r`n" } else { $nl = "`n" }
  $tab = "`t"
  # .NET Regex.Replace: $$ => literal $; ${code ...} in replacement would be
  # parsed as a named group reference, so escape as $${code ...} (as in 0001).
  # Indentation: the matched reject line sits at 4 tabs (inside the 3-tab
  # "} else {"), so the guard starts at 4 tabs and its body at 5.
  $replacement = (
    ($tab * 4) + '// [su] tsgo (TS7 native preview) can crash on Windows CI with a' + $nl +
    ($tab * 4) + '// non-zero exit while reporting 0 type errors. Real diagnostics' + $nl +
    ($tab * 4) + '// always produce "error TSxxxx" lines, which runReporter echoes' + $nl +
    ($tab * 4) + '// above. Downgrade "crashed but no errors" to a warning so' + $nl +
    ($tab * 4) + '// packaging is not blocked; genuine type errors still fail.' + $nl +
    ($tab * 4) + 'const errorLines = lines.filter(line => /error \w+:/.test(line));' + $nl +
    ($tab * 4) + 'if (errorLines.length === 0) {' + $nl +
    ($tab * 5) + 'fancyLog.warn(`[su] tsgo exited with code $${code ?? ''unknown''} but reported 0 errors; treating as non-blocking (native compiler crash?)`);' + $nl +
    ($tab * 5) + 'Promise.resolve(onComplete?.()).then(() => resolve(), reject);' + $nl +
    ($tab * 4) + '} else {' + $nl +
    ($tab * 5) + 'reject(new Error(`tsgo exited with code $${code ?? ''unknown''}`));' + $nl +
    ($tab * 4) + '}'
  )
  $tsgoContent = [regex]::Replace($tsgoContent, $pattern, $replacement, 1)
  if (-not $tsgoContent.Contains($suTsgoMarker)) {
    throw "Patch 0002 failed: marker missing after replace"
  }
  if ($tsgoContent -notmatch 'errorLines\.length === 0') {
    throw "Patch 0002 failed: guard missing after replace"
  }
  Set-FileUtf8NoBom -Path $tsgoTs -Content $tsgoContent
  Write-Host "==> applied patch 0002-tsgo-exit2-tolerance -> build/lib/tsgo.ts"
}

# --- 0003: allow extensions to contribute to Help / Preferences menus ---
# vscode 1.136 apiMenus no longer lists MenubarHelpMenu, so package.json
# contributions (用户手册) are silently dropped.
$menusTs = Join-Path $Vendor 'src/vs/workbench/services/actions/common/menusExtensionPoint.ts'
if (-not (Test-Path $menusTs)) {
  throw "Expected upstream file missing: $menusTs"
}
$menusContent = [System.IO.File]::ReadAllText($menusTs)
$suMenuMarker = "key: 'MenubarHelpMenu'"
if ($menusContent.Contains($suMenuMarker)) {
  Write-Host "==> patch 0003-menubar-help already applied"
} else {
  $anchor = "key: 'menuBar/home',"
  $idx = $menusContent.IndexOf($anchor)
  if ($idx -lt 0) {
    throw "Patch 0003 failed: could not locate menuBar/home in $menusTs"
  }
  # Insert a sibling entry before the home-menu object.
  $insertAt = $menusContent.LastIndexOf("`t{", $idx)
  if ($insertAt -lt 0) {
    throw "Patch 0003 failed: could not locate object start before menuBar/home"
  }
  if ($menusContent -match "`r`n") { $nl = "`r`n" } else { $nl = "`n" }
  $tab = "`t"
  $block = (
    $tab + '{' + $nl +
    $tab + $tab + "// [su] vscode 1.136 dropped Help/Preferences from extension apiMenus." + $nl +
    $tab + $tab + "key: 'MenubarHelpMenu'," + $nl +
    $tab + $tab + 'id: MenuId.MenubarHelpMenu,' + $nl +
    $tab + $tab + "description: localize('menus.help', ""The top-level Help menu"")," + $nl +
    $tab + '},' + $nl +
    $tab + '{' + $nl +
    $tab + $tab + "key: 'MenubarPreferencesMenu'," + $nl +
    $tab + $tab + 'id: MenuId.MenubarPreferencesMenu,' + $nl +
    $tab + $tab + "description: localize('menus.preferences', ""The top-level Preferences menu"")," + $nl +
    $tab + '},' + $nl
  )
  $menusContent = $menusContent.Insert($insertAt, $block)
  if (-not $menusContent.Contains($suMenuMarker)) {
    throw "Patch 0003 failed: marker missing after insert"
  }
  Set-FileUtf8NoBom -Path $menusTs -Content $menusContent
  Write-Host "==> applied patch 0003-menubar-help -> menusExtensionPoint.ts"
}

# --- 0004: replace the workbench title-bar mark with the su SVG ---
# [su] Keep the existing .window-appicon layout and window-system behavior.
$workbenchIcon = Join-Path $Vendor 'src/vs/workbench/browser/media/code-icon.svg'
$suIcon = Join-Path $Root 'branding/icons/master/su.svg'
if (-not (Test-Path -LiteralPath $workbenchIcon -PathType Leaf)) {
  throw "Patch 0004 failed: expected upstream icon missing: $workbenchIcon"
}
$suIconContent = [System.IO.File]::ReadAllText($suIcon)
if ([System.IO.File]::ReadAllText($workbenchIcon) -cne $suIconContent) {
  Set-FileUtf8NoBom -Path $workbenchIcon -Content $suIconContent
  Write-Host "==> applied patch 0004-workbench-icon -> code-icon.svg"
}

# --- 0005: use the su display version in the desktop About dialog ---
function Set-ProductVersionPatch {
  param([string]$RelativePath, [string]$Anchor, [string]$Replacement)
  $target = Join-Path $Vendor $RelativePath
  if (-not (Test-Path $target)) {
    throw "Patch 0005 failed: expected upstream file missing: $target"
  }
  $content = [System.IO.File]::ReadAllText($target)
  if ($content.Contains("`r`n")) {
    $Replacement = $Replacement.Replace("`n", "`r`n")
  }
  if ($content.Contains($Replacement)) { return }
  $index = $content.IndexOf($Anchor, [System.StringComparison]::Ordinal)
  if ($index -lt 0) {
    throw "Patch 0005 failed: could not locate anchor in $target"
  }
  $updated = $content.Remove($index, $Anchor.Length).Insert($index, $Replacement)
  Set-FileUtf8NoBom -Path $target -Content $updated
  Write-Host "==> applied patch 0005-product-version -> $RelativePath"
}

Set-ProductVersionPatch -RelativePath 'src/vs/base/common/product.ts' `
  -Anchor 'export interface IProductConfiguration {' `
  -Replacement ('export interface IProductConfiguration {' + "`n`t" + 'readonly suVersion?: string; // [su] Release version shown in About; not the extension engine version.')
Set-ProductVersionPatch -RelativePath 'src/vs/platform/dialogs/electron-browser/dialog.ts' `
  -Anchor 'let version = productService.version;' `
  -Replacement 'let version = productService.suVersion ?? productService.version; // [su] Display the su release version.'
Set-ProductVersionPatch -RelativePath 'src/vs/workbench/browser/parts/dialogs/dialog.ts' `
  -Anchor "productService.version || 'Unknown'," `
  -Replacement "(productService.suVersion ?? productService.version) || 'Unknown', // [su] Display the su release version."

Write-Host "==> apply-patches done"
