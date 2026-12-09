# Vendored Android runtime libraries

No runtime libraries are currently needed. Commit each approved Android-compatible JAR and its checksum in `dependencies.sha256`, including required transitives. Record the exact upstream version, download source and license here, and commit the required notices. Use simple JAR filenames with no spaces.

The build does not fetch dependencies. Each listed JAR goes to `javac` and to D8 as a program input. Non-class resources are copied to the APK at their original paths; duplicate paths fail the build. AARs, native libraries, and multi-release JARs need additional build support before adoption.