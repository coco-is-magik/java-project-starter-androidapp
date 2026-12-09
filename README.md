# Java Project Build & Test Toolkit

This repository includes shell scripts to manage Java project builds, dependencies, and testing using a minimal toolchain approach. It avoids traditional build tools (like Maven or Gradle) and instead relies on `bash`, `javac`, and `jar`.

## Android starter

The existing `./build.sh` still builds the JVM JAR. Use `./build.sh android` for the Android app. It builds one signed **debug** APK at `dist/android/app-debug.apk` using Bash, JDK 17 or later, and standalone Android SDK tools; it does not download packages or use Maven or Gradle. The Android source is in `android/`, and the app currently has no third-party dependencies. See `android/vendor/README.md` for adding and packaging vendored runtime JARs.

### Run on the development machine

```bash
bash android/run.sh           # Build, install, and launch in the emulator
bash android/run.sh --smoke   # Headless launch check, then exit
```

The runner uses `starter-api36` and falls back to `$HOME/Android/Sdk` if the configured SDK is incomplete. It reuses a running instance of that AVD without shutting it down. Otherwise it starts one on port 5568 and keeps it open until you close it or press Ctrl+C. Use `--headless` to keep a session running without a window. The smoke test stops the emulator only if it started it. If emulator startup fails, check `dist/android/emulator.log`.

### One-time SDK and emulator setup

Set `ANDROID_HOME` to your SDK directory (for example, `export ANDROID_HOME="$HOME/Android/Sdk"` for a user-owned SDK). Install packages using a user who can write to it. Run the SDK Manager from that SDK's command-line tools when available. On an x86_64 Linux host:

```bash
sdkmanager --sdk_root="$ANDROID_HOME" 'platforms;android-36' 'build-tools;36.0.0' \
  platform-tools emulator 'system-images;android-36;google_apis;x86_64'
"$ANDROID_HOME/emulator/emulator" -accel-check
"$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager" create avd -n starter-api36 \
  -k 'system-images;android-36;google_apis;x86_64' -d pixel_6
"$ANDROID_HOME/emulator/emulator" -avd starter-api36
```

Add `-no-window` for headless testing; wait for the home screen (or for `adb shell getprop sys.boot_completed` to report `1`). Then, in a separate terminal:

```bash
./build.sh android
adb devices -l
bash android/deploy.sh emulator-5554  # Use the actual serial shown by adb.
```

The same deploy command accepts a phone's serial. It installs or updates the APK and launches the starter activity. The app supports API 23 and up in its manifest, but must still be tested on the minimum version before release. The local debug key is reused from `${ANDROID_USER_HOME:-$HOME/.android}/debug.keystore`; don't share it or use it for release. Production signing and Play publication are not configured.

Run `bash android/test-build.sh` to verify that a vendored test JAR's classes and resources are packaged and a bad checksum is rejected. This test does not require a running emulator.

---

## 📦 Build Instructions

### Prerequisites

- Java JDK 8 or higher
- Unix-like shell (Linux, macOS, WSL)
- Optional `.jar` dependencies in `lib/`

### Directory Structure
project-root/</br>
├── build.sh</br>
├── run_tests.sh</br>
├── update_libs.sh</br>
├── lib.config</br>
├── src/</br>
│ ├── main/</br>
│ │ ├── java/</br>
│ │ └── resources/ # optional</br>
│ └── test/</br>
│ └── Test.java # or any other test runner class</br>
├── lib/ # auto-managed</br>
├── dist/ # generated output JARs</br>
├── bin/ # intermediate class files</br>
└── test/ # compiled test classes</br>

---

## 🔧 `build.sh` – Building the Project

This script compiles your Java source files, resolves the main class, and produces a self-contained JAR.

### Usage

```bash
chmod +x build.sh
./build.sh
```
Outputs a JAR file to dist/ named like: YourProject_May212025.jar

```bash
java -jar "$(./build.sh)"
```
Will build and run the application in one line.

Automatically:
- Extracts non-JUnit dependencies into bin/
- Compiles Java source from src/main/java
- Copies resources from src/main/resources (if any)
- Resolves and sets the main class in the JAR manifest
## 📚 `update_libs.sh` – Managing Dependencies

Use this script to populate the `lib/` folder by fetching `.jar` files from Maven Central or GitHub Releases.

### Usage

```bash
chmod +x update_libs.sh
./update_libs.sh
```
### Configuration File: lib.config

Specify dependencies per line.
#### Maven Format:
```bash
group.id:artifact-id
group.id:artifact-id:classifier
group.id:artifact-id:classifier:version
```
Examples:
```bash
org.slf4j:slf4j-api
com.google.code.gson:gson::2.8.9
```

#### Github Format:
```bash
github:owner/repo:asset-name-substring
```
Examples:
```bash
github:SomeUser/SomeRepo:natives-linux.jar
```
### Behavior
- Clears the lib/ and extracted_jars/ directories before downloading
- Automatically creates lib/ if it doesn't exist
- Resolves latest versions from Maven if not explicitly provided
- Adds optional classifier support (e.g., native libraries)

## ✅ `run_tests.sh` – Compiling & Running Tests

This script builds the project, compiles test classes, and executes a test runner.

### Usage

```bash
chmod +x run_tests.sh
./run_tests.sh
```
### Behavior
- Invokes build.sh and captures the path to the generated JAR
- Compiles test sources from src/test/ into the test/ directory
- Uses the built JAR and any libraries in lib/ as the classpath
- Executes the test.Test class, passing the JAR path as a command-line argument

### Output
- Compilation errors (if any) are printed to the terminal
- The test runner (test.Test) is executed and its output is shown

### 🧰 Notes

- Assumes a `public static void main(String[] args)` method exists in `test.Test`
- The script expects `junit` or other test dependencies to be available in `lib/`
- The test JAR path is passed to the test runner as its first argument
- `test/` is used only for compiled test class output and is cleared on each run
