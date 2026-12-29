# Run a fixed simulation in a separate process. Only the benchmark child can be stopped.
param([ValidateSet("300000","3000000")][string]$Population="300000")
$ErrorActionPreference="Stop"
$counter=[System.Diagnostics.PerformanceCounter]::new("Memory","Available MBytes")
$run=[System.Diagnostics.Process]::new()
try {
    if ($counter.NextValue() -lt 1600) { throw "At least 1600 MiB of available RAM required to start" }
    $settings=$run.StartInfo
    $settings.FileName=(Get-Command node.exe).Source
    $settings.WorkingDirectory=Split-Path $PSScriptRoot
    $settings.UseShellExecute=$false
    $settings.CreateNoWindow=$true
    $settings.Arguments="--max-old-space-size=192 tools/bench-integrated.mjs"
    foreach ($key in @($settings.EnvironmentVariables.Keys)) {
        if ($key -like 'TELHI_*') { $settings.EnvironmentVariables.Remove($key) }
    }
    $settings.EnvironmentVariables["TELHI_FIXED"]="1"
    $settings.EnvironmentVariables["TELHI_POPULATION"]=$Population
    $settings.RedirectStandardOutput=$true
    $settings.RedirectStandardError=$true
    if (!$run.Start()) { throw "Benchmark did not start" }
    try {
        $outTask=$run.StandardOutput.ReadToEndAsync()
        $errTask=$run.StandardError.ReadToEndAsync()
        $peak=0L
        while (!$run.WaitForExit(100)) {
            $run.Refresh()
            $peak=[Math]::Max($peak,$run.WorkingSet64)
            if ($peak -gt 550MB -or $run.PrivateMemorySize64 -gt 650MB -or $counter.NextValue() -lt 1200) {
                throw "Benchmark stopped to preserve available RAM"
            }
        }
        $outTask.Result
        if ($run.ExitCode -ne 0) { throw $errTask.Result }
        "Sampled peak working set {0:N1} MiB" -f ($peak/1MB)
    } finally {
        if (!$run.HasExited) { $run.Kill(); $run.WaitForExit() }
    }
} finally {
    $counter.Dispose()
    $run.Dispose()
}
