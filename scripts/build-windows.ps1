[CmdletBinding()]
param(
    [string]$CudaArchitectures = "52;75;86",
    [ValidateRange(1, 64)]
    [int]$Parallel = 8,
    [switch]$Fresh
)

$ErrorActionPreference = "Stop"

$projectRoot = Split-Path $PSScriptRoot -Parent
$sourceDir = Join-Path $projectRoot "third_party\llama.cpp"
$buildDir = Join-Path $projectRoot "build\llama-win-cuda-rpc"
$distDir = Join-Path $projectRoot "dist\netference-win-x64-cuda12"
$runtimeScripts = Join-Path $projectRoot "runtime-scripts"
$pinnedCommitPath = Join-Path $projectRoot "PINNED_LLAMA_COMMIT"

foreach ($command in "cmake", "nvcc", "git") {
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
        throw "$command is required but was not found in PATH"
    }
}

if (-not (Test-Path -LiteralPath $pinnedCommitPath -PathType Leaf)) {
    throw "Pinned llama.cpp revision was not found: $pinnedCommitPath"
}
$pinnedCommit = (Get-Content -LiteralPath $pinnedCommitPath -Raw).Trim()
if ($pinnedCommit -notmatch '^[0-9a-f]{40}$') {
    throw "Invalid llama.cpp revision in ${pinnedCommitPath}: $pinnedCommit"
}

if (-not (Test-Path (Join-Path $sourceDir "CMakeLists.txt"))) {
    New-Item -ItemType Directory -Path (Split-Path $sourceDir -Parent) -Force | Out-Null
    Write-Host "Cloning llama.cpp into $sourceDir"
    & git clone https://github.com/ggml-org/llama.cpp.git $sourceDir
    if ($LASTEXITCODE -ne 0) { throw "Unable to clone llama.cpp (exit code $LASTEXITCODE)" }
}

$sourceCommit = (& git -C $sourceDir rev-parse HEAD).Trim()
if ($sourceCommit -ne $pinnedCommit) {
    Write-Host "Checking out pinned llama.cpp revision $pinnedCommit"
    & git -C $sourceDir fetch origin $pinnedCommit --depth 1
    if ($LASTEXITCODE -ne 0) { throw "Unable to fetch pinned llama.cpp revision" }
    & git -C $sourceDir checkout --detach $pinnedCommit
    if ($LASTEXITCODE -ne 0) { throw "Unable to check out pinned llama.cpp revision" }
}

# CUDA 12.3 predates the installed VS 2022 17.14 toolset. These are the
# vendor-provided version-check overrides; remove them after upgrading to a
# CUDA 12.x release that supports the installed compiler directly.
$oldNvccPrependFlags = $env:NVCC_PREPEND_FLAGS
$env:NVCC_PREPEND_FLAGS = "--allow-unsupported-compiler -D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH"

try {
    $configureArgs = @(
        "-S", $sourceDir,
        "-B", $buildDir,
        "-G", "Visual Studio 17 2022",
        "-A", "x64",
        "-DGGML_CUDA=ON",
        "-DGGML_RPC=ON",
        "-DCMAKE_CUDA_ARCHITECTURES=$CudaArchitectures",
        "-DLLAMA_BUILD_TESTS=OFF",
        "-DLLAMA_BUILD_EXAMPLES=OFF",
        "-DLLAMA_BUILD_TOOLS=ON",
        "-DLLAMA_BUILD_SERVER=ON",
        "-DGGML_CUDA_GRAPHS=OFF"
    )

    if ($Fresh) {
        & cmake --fresh @configureArgs
    } else {
        & cmake @configureArgs
    }
    if ($LASTEXITCODE -ne 0) { throw "CMake configure failed with exit code $LASTEXITCODE" }

    & cmake --build $buildDir --config Release `
        --target llama-server llama-cli llama-bench ggml-rpc-server `
        --parallel $Parallel
    if ($LASTEXITCODE -ne 0) { throw "CMake build failed with exit code $LASTEXITCODE" }
} finally {
    $env:NVCC_PREPEND_FLAGS = $oldNvccPrependFlags
}

$binDir = Join-Path $buildDir "bin\Release"
New-Item -ItemType Directory -Path $distDir -Force | Out-Null
Copy-Item (Join-Path $binDir "*") $distDir -Force

$nvccPath = (Get-Command nvcc).Source
$cudaBin = Split-Path $nvccPath -Parent
foreach ($cudaDll in "cudart64_12.dll", "cublas64_12.dll", "cublasLt64_12.dll") {
    $source = Join-Path $cudaBin $cudaDll
    if (-not (Test-Path $source)) { throw "Required CUDA runtime not found: $source" }
    Copy-Item $source $distDir -Force
}

$vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { throw "Visual Studio vswhere.exe was not found" }
$vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$redistVersion = Get-ChildItem (Join-Path $vsPath "VC\Redist\MSVC") -Directory |
    Sort-Object Name -Descending |
    Select-Object -First 1
if (-not $redistVersion) { throw "MSVC redistributable directory was not found" }

foreach ($redistName in "Microsoft.VC143.CRT", "Microsoft.VC143.OpenMP") {
    $redistDir = Join-Path $redistVersion.FullName "x64\$redistName"
    if (Test-Path $redistDir) {
        Copy-Item (Join-Path $redistDir "*.dll") $distDir -Force
    }
}

Copy-Item (Join-Path $runtimeScripts "*.ps1") $distDir -Force
Copy-Item (Join-Path $runtimeScripts "PACKAGE-README.md") $distDir -Force

$commit = (& git -C $sourceDir rev-parse HEAD).Trim()
$cudaVersion = (& nvcc --version | Select-Object -Last 1).Trim()
@(
    "llama.cpp commit: $commit"
    "CUDA architectures: $CudaArchitectures"
    "CUDA compiler: $cudaVersion"
    "Built: $(Get-Date -Format o)"
) | Set-Content (Join-Path $distDir "BUILD-INFO.txt") -Encoding utf8

Write-Host "Portable runtime assembled at: $distDir"
