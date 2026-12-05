# The Go tools in the Brewfile's go lines, and the module cache go install fills

@{
    Update = {
        Write-Step 'Go tools'
        if (-not (Get-Command go -ErrorAction SilentlyContinue)) { Write-Skip 'go not installed'; return }
        # go install @latest installs or upgrades each one, and rebuilds it with the Go that scoop
        # just updated
        $tools = @(Select-String -LiteralPath "$repo\Brewfile" -Pattern '^go "(.*)"$' | ForEach-Object { $_.Matches[0].Groups[1].Value })
        $failed = [System.Collections.Generic.List[string]]::new()
        foreach ($tool in $tools) {
            go install "$tool@latest"
            if ($LASTEXITCODE) { $failed.Add($tool) } else { Write-Ok ($tool -split '/')[-1] }
        }
        if ($failed.Count) { $todo.Add("go install failed for: $($failed -join ' ')") }

        # Matched by module path rather than name, since go install never removes anything: these
        # are left from earlier lists, and nothing updates them
        $gobin = go env GOBIN
        if (-not $gobin) { $gobin = Join-Path (go env GOPATH) bin }
        $extra = @(Get-ChildItem -LiteralPath $gobin -File -ErrorAction SilentlyContinue | Where-Object {
                $mod = go version -m $_.FullName 2>$null | ForEach-Object { if ($_ -match '^\s+path\s+(\S+)') { $Matches[1] } } | Select-Object -First 1
                $mod -notin $tools
            } | ForEach-Object Name)
        if ($extra) {
            $todo.Add("Go tools not in the Brewfile, so never updated — delete them from $($gobin.Replace($HOME, '~')) or add them: $($extra -join ' ')")
        }
    }

    Cleanup = {
        # Go never prunes it, so it keeps every version ever downloaded, and each month's go install
        # @latest adds another set. Go projects download what they need again on their next build.
        Write-Step 'Cleanup: Go module cache'
        if (-not (Get-Command go -ErrorAction SilentlyContinue)) { Write-Skip 'go not installed'; return }
        $modcache = go env GOMODCACHE
        if (-not $modcache -or -not (Test-Path -LiteralPath $modcache)) { Write-Skip 'empty'; return }
        $bytes = (Get-ChildItem -LiteralPath $modcache -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        go clean -modcache
        if ($LASTEXITCODE) {
            $todo.Add('go clean -modcache failed: read its output above')
        } else {
            Write-Ok "removed $([math]::Floor($bytes / 1MB)) MB from $($modcache.Replace($HOME, '~'))"
        }
    }
}
