$ErrorActionPreference = 'Stop'
$tokens = @($args)
$options = @(
@@OPTIONS@@
)
$launch = @(
@@LAUNCH@@
)
$helpFile = @@HELP@@
$colorFile = @@COLOR@@
$helpRequested = @@AUTOHELP@@ -and $tokens.Count -eq 0
$helpState = 0
$helpRules = @(
@@HELPRULES@@
)
$helpPages = @(
@@HELPPAGES@@
)
if ($helpFile) {
    for ($index = 0; $index -lt $tokens.Count; $index++) {
        $token = [string]$tokens[$index]
        if ($token -ceq '--') { break }
        if ($token -ceq '-V' -or $token -ceq '--version') { $helpRequested = $false; break }
        if ($token -ceq '-h' -or $token -ceq '--help') { $helpRequested = $true; continue }
        $matched = $false
        $fallback = $false
        foreach ($rule in $helpRules) {
            if ($rule.State -ne $helpState) { continue }
            $exact = $token -ceq $rule.Flag
            $attached = $rule.Arity -eq 1 -and $rule.Flag.StartsWith('--') -and
                $token.StartsWith($rule.Flag + '=', [StringComparison]::Ordinal)
            if (-not $exact -and -not $attached) { continue }
            $matched = $true
            if ($rule.Target -ne $helpState) {
                if ($helpRequested) { $fallback = $true }
                $helpState = $rule.Target
            } elseif ($rule.Arity -eq 1 -and $exact) { $index++ }
            break
        }
        if ($fallback -or (@@STRICTROOT@@ -and $helpState -eq 0 -and -not $matched)) { $helpRequested = $false; break }
    }
}
if ($helpFile -and $helpRequested) {
    $helpFile = $helpPages[$helpState].Plain
    $colorFile = $helpPages[$helpState].Color
    if ($colorFile -and -not [Console]::IsOutputRedirected -and -not $env:NO_COLOR -and
        $env:TERM -cne 'dumb' -and ($env:WT_SESSION -or $env:ANSICON -or $env:TERM)) {
        $helpFile = $colorFile
    }
    try {
        $bytes = [IO.File]::ReadAllBytes($helpFile)
        $stream = [Console]::OpenStandardOutput()
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush()
        exit 0
    } catch { [Console]::Error.WriteLine($_.Exception.Message); exit 127 }
}
$rest = [Collections.Generic.List[string]]::new()
$stopped = $false
for ($index = 0; $index -lt $tokens.Count; $index++) {
    $token = [string]$tokens[$index]
    if ($stopped -or $token -ceq '--') {
        $stopped = $true; $rest.Add($token); continue
    }
    $matched = $null
    $attached = $false
    $value = $null
    foreach ($option in $options) {
        if ($token -ceq $option.Flag) { $matched = $option; break }
        if ($option.Arity -eq 1 -and $option.Flag.StartsWith('--') -and
            $token.StartsWith($option.Flag + '=', [StringComparison]::Ordinal)) {
            $matched = $option; $attached = $true
            $value = $token.Substring($option.Flag.Length + 1); break
        }
    }
    if ($null -eq $matched) { $rest.Add($token); continue }
    if ($matched.Index -eq -2) { $stopped = $true; $rest.Add($token); continue }
    if ($matched.Index -lt 0) { $rest.Add($token) }
    if ($matched.Arity -eq 1 -and -not $attached) {
        $index++
        if ($index -eq $tokens.Count) { [Console]::Error.WriteLine("Missing value for $token"); exit 2 }
        $value = [string]$tokens[$index]
        if ($matched.Index -lt 0) { $rest.Add($value) }
    }
    if ($matched.Index -ge 0) {
        if ($matched.Arity -eq 0) { $value = $launch[$matched.Index].Target }
        $launch[$matched.Index].Value = $value
    }
}
function Quote-Argument([string]$value) {
    $quoted = [regex]::Replace($value, '(\\*)"', '$1$1\"')
    $quoted = [regex]::Replace($quoted, '(\\+)$', '$1$1')
    return '"' + $quoted + '"'
}
$forward = [Collections.Generic.List[string]]::new()
$forward.Add(@@PROJECT@@)
foreach ($option in $launch) {
    if ($null -eq $option.Value) { continue }
    $forward.Add($option.Target)
    if ($option.Opt) { $forward.Add($option.Value) }
}
$forward.Add(@@ENTRY@@)
$forward.AddRange($rest)
$start = [Diagnostics.ProcessStartInfo]::new()
$start.FileName = @@JULIA@@
$start.UseShellExecute = $false
$start.Arguments = (($forward | ForEach-Object { Quote-Argument $_ }) -join ' ')
try {
    $process = [Diagnostics.Process]::Start($start)
    $process.WaitForExit()
    exit $process.ExitCode
} catch { [Console]::Error.WriteLine($_.Exception.Message); exit 127 }
