param(
    [Parameter(Mandatory)][string]$SharedBluePath,
    [string]$FirebaseCli,
    [switch]$IncludeMsShowroomPreview
)

$ErrorActionPreference = 'Stop'
$project = 'rifit-fb9a1'
$msSite = 'rifit-fb9a1-ms'
$appSite = 'rifit-fb9a1-blue'
$sharedBlue = (Resolve-Path -LiteralPath $SharedBluePath).ProviderPath
if ($FirebaseCli) {
    $FirebaseCli = (Resolve-Path -LiteralPath $FirebaseCli).ProviderPath
}

$sources = @(
    @{ root = $PSScriptRoot; target = 'ms'; site = $msSite; publicPath = 'ms-public' }
    @{ root = $sharedBlue; target = 'blue'; site = $appSite; publicPath = 'app-public' }
)
$hosting = foreach ($source in $sources) {
    $rc = Get-Content -LiteralPath (Join-Path $source.root '.firebaserc') -Raw | ConvertFrom-Json -AsHashtable
    $targets = @($rc.targets[$project].hosting[$source.target])
    $config = (Get-Content -LiteralPath (Join-Path $source.root 'firebase.json') -Raw | ConvertFrom-Json -AsHashtable).hosting
    if ($rc.projects.default -ne $project -or
        $targets.Count -ne 1 -or $targets[0] -ne $source.site -or
        $config.target -ne $source.target -or $config.public -ne 'public') {
        throw "Unexpected Firebase Hosting configuration in $($source.root)"
    }

    $source.files = Join-Path $source.root $config.public
    foreach ($name in @('index.html', 'assets/refit-thumbnail.png', 'workspace/index.html', 'workspace/main.dart.js')) {
        if (!(Test-Path -LiteralPath (Join-Path $source.files $name) -PathType Leaf)) {
            throw "Missing $name in $($source.files). Build the Flutter Web workspace first."
        }
    }
    $config.public = $source.publicPath
    $config
}

$stage = [System.IO.Directory]::CreateTempSubdirectory('refit-dual-hosting-').FullName
try {
    foreach ($source in $sources) {
        Copy-Item -LiteralPath $source.files -Destination (Join-Path $stage $source.publicPath) -Recurse
    }
    if ($IncludeMsShowroomPreview) {
        $mediaRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../RIFIT/qa/showroom')).ProviderPath
        $manifest = Join-Path $mediaRoot 'sources.json'
        $clips = Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json
        $mediaStage = Join-Path $stage 'ms-public/showroom-qa'
        New-Item -ItemType Directory -Path $mediaStage | Out-Null
        Copy-Item -LiteralPath $manifest -Destination $mediaStage
        foreach ($clip in $clips) {
            if ($clip.id -cnotmatch '^dart-[0-9]{8}$') {
                throw 'Unexpected showroom preview company ID.'
            }
            $destination = Join-Path $mediaStage $clip.id
            New-Item -ItemType Directory -Path $destination | Out-Null
            foreach ($file in @('intro.mp4', 'poster.jpg', 'captions.vtt')) {
                $sourceFile = Join-Path (Join-Path $mediaRoot $clip.id) $file
                Copy-Item -LiteralPath $sourceFile -Destination $destination
            }
        }
    }
    @{ hosting = @($hosting) } | ConvertTo-Json -Depth 16 |
        Set-Content -LiteralPath (Join-Path $stage 'firebase.json') -Encoding utf8NoBOM
    @{
        projects = @{ default = $project }
        targets = @{ $project = @{ hosting = @{ ms = @($msSite); blue = @($appSite) } } }
    } | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $stage '.firebaserc') -Encoding utf8NoBOM

    Push-Location -LiteralPath $stage
    try {
        $deployArgs = @('deploy', '--project', $project, '--only', 'hosting:ms,hosting:blue', '--non-interactive')
        if ($FirebaseCli) {
            & node $FirebaseCli @deployArgs
        } else {
            & firebase @deployArgs
        }
        if ($LASTEXITCODE -ne 0) { throw "Firebase Hosting deploy failed with status $LASTEXITCODE" }
    } finally {
        Pop-Location
    }
} finally {
    $resolved = (Resolve-Path -LiteralPath $stage).ProviderPath
    if ($resolved -eq $stage -and (Split-Path -Leaf $resolved) -like 'refit-dual-hosting-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}

