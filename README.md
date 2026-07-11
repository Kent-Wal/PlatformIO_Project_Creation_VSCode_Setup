# PlatformIO Project Creation VS Code Setup

`pio-init` wraps `pio init` and then sets up clangd / VS Code so a new PlatformIO project is ready to edit. It is safe to re-run on the same project: unchanged config files are left alone, and `.gitignore` entries are not duplicated.

This Platform IO wrapper can be used if you are using the clangd extension for development. Clangd throws some linter warnings that are purely visual and don't affect anything from not running properly. By running this wrapper it will create files to supress those linter warnings device wide.

## What It Does
After a successful init it:

1. Writes `.vscode/settings.json` (clangd query-driver + compile-commands dir)
2. Writes `.clangd` (ESP32 toolchain `CompileFlags` + `CompilationDatabase: .`)
3. Appends ignore entries to PlatformIO's `.gitignore`
4. Generates `compile_commands.json` via `pio run -t compiledb`

## Install

Requires `pio` (PlatformIO Core) on `PATH`. Always `cd` into this repository before the install commands so path helpers like `$(pwd)` resolve correctly.

### Linux

```bash
cd /path/to/PlatformIO_Project_Creation_VSCode_Setup
chmod +x bin/pio-init
mkdir -p "$HOME/.local/bin"
ln -sf "$(pwd)/bin/pio-init" "$HOME/.local/bin/pio-init"
```

`~/.local/bin` is on `PATH` for most Linux desktops. Confirm:

```bash
which pio-init
pio-init --help
```

If the current terminal does not find it yet, run `hash -r` or open a new terminal.

### macOS

```bash
cd /path/to/PlatformIO_Project_Creation_VSCode_Setup
chmod +x bin/pio-init
mkdir -p "$HOME/.local/bin"
ln -sf "$(pwd)/bin/pio-init" "$HOME/.local/bin/pio-init"
```

If `which pio-init` fails, add `~/.local/bin` to your `PATH`. For zsh (default on modern macOS), add this to `~/.zshrc`, then run `source ~/.zshrc`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

Confirm:

```bash
which pio-init
pio-init --help
```

### Windows (PowerShell)

`bin/pio-init.ps1` is the Windows wrapper. Open PowerShell, `cd` into this repository, then:

```powershell
cd C:\path\to\PlatformIO_Project_Creation_VSCode_Setup

# Allow local scripts for your user (one-time, if needed)
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned

$userBin = Join-Path $env:USERPROFILE 'bin'
New-Item -ItemType Directory -Force -Path $userBin | Out-Null
Copy-Item -Force .\bin\pio-init.ps1 (Join-Path $userBin 'pio-init.ps1')

# Add %USERPROFILE%\bin to your user PATH if it is not already there
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if ($userPath -notlike "*$userBin*") {
  [Environment]::SetEnvironmentVariable('Path', "$userBin;$userPath", 'User')
  $env:Path = "$userBin;$env:Path"
}
```

Confirm in a new PowerShell window:

```powershell
Get-Command pio-init
pio-init --help
```

Requires `pio` on your Windows `PATH` (PlatformIO Core). Config paths use `%USERPROFILE%\.platformio`.

## Usage

Same flags as `pio init`:

```bash
pio-init --board esp32dev
pio-init --board esp32dev --project-dir Some-Folder-Name
```

`--project-dir` / `-d` only tells PlatformIO where to create the project. The wrapper creates that directory if needed, resolves the absolute path (or uses the current directory), and writes configs there.

You can also run `pio-init` on an existing PlatformIO project folder (for example from inside the project, or with `--project-dir`). After it finishes, run **Developer: Reload Window** in VS Code / Cursor so clangd picks up the new config and the linter warnings are suppressed.

Extra wrapper flag (not forwarded to `pio`):

```bash
pio-init --board esp32dev --skip-compiledb
```

`compiledb` downloads/builds toolchains as needed and is slower than bare `pio init`. Use `--skip-compiledb` when you only want the config files.
