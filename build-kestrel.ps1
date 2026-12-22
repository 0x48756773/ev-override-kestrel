param(
    # Build folder to create. KestrelEngine\build is the long-lived development build; the default
    # leaves it alone.
    [string]$BuildDir = (Join-Path $PSScriptRoot 'KestrelEngine\build-prototype'),
    [ValidateSet('Debug', 'Release')] [string]$Config = 'Debug',
    [switch]$Clean,         # delete $BuildDir first
    [switch]$SkipTests
)
# Builds the Kestrel engine for Windows from source in one folder, using the workspace's MSYS2
# toolchain (msys64 here, C:\msys64, or the folder in EVO_MSYS2). Steps:
#   1. Check the MSYS2 tools and libraries and the engine submodules.
#   2. LuaJIT 2.1, static, built from a copy of submodules\LuaJIT in an MSYS2 MinGW64 shell (CMake
#      does not build it).
#   3. GLFW 3.4, static, built from submodules\glfw and installed under <BuildDir>\windows-deps.
#   4. Kestrel with CMake and Ninja (clang++), then the engine tests with CTest.
# Each step logs to <BuildDir>\logs. Nothing outside <BuildDir> is written.
$ErrorActionPreference = 'Stop'
$workspace = $PSScriptRoot
$engine = Join-Path $workspace 'KestrelEngine'
# MSYS2: named by EVO_MSYS2, beside this repository's files, or where its installer puts it.
$msys = @($env:EVO_MSYS2, (Join-Path $workspace 'msys64'), 'C:\msys64') |
    Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'usr\bin\bash.exe')) } | Select-Object -First 1
if (-not $msys) { throw 'MSYS2 was not found in C:\msys64. Install it from https://www.msys2.org, or name its folder in EVO_MSYS2.' }
$mingw = Join-Path $msys 'mingw64'
$BuildDir = [System.IO.Path]::GetFullPath($BuildDir)
$logs = Join-Path $BuildDir 'logs'
$timer = [Diagnostics.Stopwatch]::StartNew()

function Invoke-Step([string]$name, [string]$exe, [string]$arguments, [string]$workingDir = $BuildDir) {
    # Runs a native tool with stdout and stderr captured in a log, so compiler warnings on stderr
    # are not treated as PowerShell errors.
    $log = Join-Path $logs "$name.log"
    $err = Join-Path $logs "$name.stderr.log"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $workingDir -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput $log -RedirectStandardError $err
    Add-Content -LiteralPath $log -Value (Get-Content -LiteralPath $err -Raw)
    Remove-Item -LiteralPath $err
    '{0,-16} exit {1}  {2:N0} s  {3}' -f $name, $p.ExitCode, $sw.Elapsed.TotalSeconds, $log
    if ($p.ExitCode -ne 0) {
        Get-Content -LiteralPath $log -Tail 30
        throw "$name failed with exit code $($p.ExitCode). See $log"
    }
}

# --- 1. Prerequisites ----------------------------------------------------------------------------
$tools = 'clang++.exe', 'clang.exe', 'gcc.exe', 'cmake.exe', 'ninja.exe', 'mingw32-make.exe', 'python.exe'
$libs = 'libfreetype.dll.a', 'libopenal.dll.a', 'libpng.dll.a', 'libz.dll.a', 'libbz2.dll.a', 'libglew32.dll.a'
$missing = @($tools | Where-Object { -not (Test-Path (Join-Path $mingw "bin\$_")) }) +
           @($libs | Where-Object { -not (Test-Path (Join-Path $mingw "lib\$_")) })
if ($missing) {
    throw ("Missing from $mingw : $($missing -join ', '). Install the MSYS2 packages with:`n" +
        "  & '$msys\usr\bin\bash.exe' -lc 'pacman -S --needed mingw-w64-x86_64-clang mingw-w64-x86_64-gcc " +
        "mingw-w64-x86_64-cmake mingw-w64-x86_64-ninja mingw-w64-x86_64-make mingw-w64-x86_64-freetype mingw-w64-x86_64-openal mingw-w64-x86_64-glew " +
        "mingw-w64-x86_64-libpng mingw-w64-x86_64-zlib mingw-w64-x86_64-bzip2 mingw-w64-x86_64-python'")
}
$submodules = 'glfw\CMakeLists.txt', 'LuaJIT\src\Makefile', 'graphite\CMakeLists.txt', 'imgui\imgui.h', 'lua_bridge\Source\LuaBridge\LuaBridge.h',
              'glm\glm\glm.hpp', 'freetype\CMakeLists.txt', 'minimp3\minimp3.h'
$absent = @($submodules | Where-Object { -not (Test-Path (Join-Path $engine "submodules\$_")) })
if ($absent) { throw "Missing engine submodules ($($absent -join ', ')). Run: git -C '$engine' submodule update --init --recursive" }
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'git is required on PATH.' }

if ($Clean -and (Test-Path -LiteralPath $BuildDir)) {
    if ($BuildDir -eq [System.IO.Path]::GetFullPath((Join-Path $engine 'build'))) { throw 'Refusing to clean the development build folder.' }
    Get-ChildItem -LiteralPath $BuildDir -Force | Remove-Item -Recurse -Force
}
New-Item -ItemType Directory -Force $logs | Out-Null
$originalPath = $env:Path
# Only the MinGW toolchain, Windows and git: no MSYS shell, so LuaJIT's Makefile uses cmd.
$git = Split-Path -Parent (Get-Command git).Source
$env:Path = (Join-Path $mingw 'bin') + ";$env:SystemRoot\System32;$env:SystemRoot;$git"
try {
    "Kestrel $Config build in $BuildDir"
    "  clang: $((& (Join-Path $mingw 'bin\clang++.exe') --version | Select-Object -First 1))"
    "  cmake: $((& (Join-Path $mingw 'bin\cmake.exe') --version | Select-Object -First 1))"
    "  engine: $(git -C $engine rev-parse --short HEAD) on $(git -C $engine rev-parse --abbrev-ref HEAD), $(@(git -C $engine status --porcelain).Count) local changes"

    # --- 2. LuaJIT ---------------------------------------------------------------------------------
    $luajit = Join-Path $BuildDir 'luajit'
    if (-not (Test-Path (Join-Path $luajit 'src\libluajit.a'))) {
        New-Item -ItemType Directory -Force $luajit | Out-Null
        $tar = Join-Path $BuildDir 'luajit-source.tar'
        Invoke-Step 'luajit-export' 'git' ('-C "{0}" archive --format=tar -o "{1}" HEAD' -f (Join-Path $engine 'submodules\LuaJIT'), $tar)
        Invoke-Step 'luajit-extract' "$env:SystemRoot\System32\tar.exe" ('-xf "{0}" -C "{1}"' -f $tar, $luajit)
        Remove-Item -LiteralPath $tar
        # LuaJIT's Makefile needs a POSIX shell (its version step is shell syntax), so it runs in an
        # MSYS2 MinGW64 login shell, the build environment LuaJIT documents for MinGW.
        $posix = '/' + $luajit.Substring(0, 1).ToLower() + $luajit.Substring(2).Replace('\', '/') + '/src'
        $env:MSYSTEM = 'MINGW64'; $env:CHERE_INVOKING = '1'
        try {
            Invoke-Step 'luajit' (Join-Path $msys 'usr\bin\bash.exe') ("-lc ""cd '{0}' && mingw32-make BUILDMODE=static -j8""" -f $posix)
        } finally {
            Remove-Item Env:\MSYSTEM, Env:\CHERE_INVOKING -ErrorAction SilentlyContinue
        }
    }

    # --- 3. GLFW -----------------------------------------------------------------------------------
    $deps = Join-Path $BuildDir 'windows-deps'
    if (-not (Test-Path (Join-Path $deps 'lib\libglfw3.a'))) {
        $glfwBuild = Join-Path $BuildDir 'glfw-dependency'
        Invoke-Step 'glfw-configure' 'cmake.exe' ('-S "{0}" -B "{1}" -G Ninja -DCMAKE_C_COMPILER=clang -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DGLFW_BUILD_DOCS=OFF -DGLFW_BUILD_EXAMPLES=OFF -DGLFW_BUILD_TESTS=OFF "-DCMAKE_INSTALL_PREFIX={2}"' -f (Join-Path $engine 'submodules\glfw'), $glfwBuild, $deps)
        Invoke-Step 'glfw-build' 'cmake.exe' ('--build "{0}"' -f $glfwBuild)
        Invoke-Step 'glfw-install' 'cmake.exe' ('--install "{0}"' -f $glfwBuild)
    }

    # --- 4. Kestrel --------------------------------------------------------------------------------
    $toForward = { param($p) $p.Replace('\', '/') }
    Invoke-Step 'kestrel-configure' 'cmake.exe' ('-S "{0}" -B "{1}" -G Ninja -DCMAKE_BUILD_TYPE={2} -DCMAKE_CXX_COMPILER=clang++ -DCMAKE_POLICY_VERSION_MINIMUM=3.10 "-DCMAKE_PREFIX_PATH={3}" "-DKESTREL_LUAJIT_LIB_DIR={4}"' -f `
        $engine, $BuildDir, $Config, (& $toForward $deps), (& $toForward (Join-Path $luajit 'src')))
    Invoke-Step 'kestrel-build' 'cmake.exe' ('--build "{0}"' -f $BuildDir)
    if (-not $SkipTests) {
        Invoke-Step 'kestrel-tests' 'ctest.exe' ('--test-dir "{0}" -j8 --output-on-failure' -f $BuildDir)
        Get-Content -LiteralPath (Join-Path $logs 'kestrel-tests.log') | Select-String 'tests passed' | ForEach-Object { "  $($_.Line.Trim())" }
    }
    foreach ($exe in 'Kestrel.exe', 'kdl.exe') {
        $item = Get-Item -LiteralPath (Join-Path $BuildDir $exe)
        '  {0}: {1:N1} MB, {2}' -f $exe, ($item.Length / 1MB), $item.LastWriteTime
    }
    'Done in {0:N1} min.' -f $timer.Elapsed.TotalMinutes
}
finally {
    $env:Path = $originalPath
}
