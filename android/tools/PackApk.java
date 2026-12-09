import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;
import java.util.zip.ZipOutputStream;

final class PackApk {
    public static void main(String[] args) throws IOException {
        if (args.length < 3) {
            throw new IllegalArgumentException("usage: PackApk resources.apk dex-dir output.apk [runtime.jar ...]");
        }
        Set<String> entries = new HashSet<>();
        try (ZipOutputStream apk = new ZipOutputStream(Files.newOutputStream(Path.of(args[2])))) {
            copyArchive(Path.of(args[0]), apk, entries, false);
            Path dex = Path.of(args[1]);
            if (!Files.isRegularFile(dex.resolve("classes.dex"))) {
                throw new IOException("D8 did not produce classes.dex");
            }
            try (var files = Files.list(dex)) {
                for (Path file : files.sorted().toList()) {
                    String name = file.getFileName().toString();
                    if (!name.matches("classes[0-9]*\\.dex") || !Files.isRegularFile(file)) {
                        throw new IOException("Unexpected D8 output: " + file);
                    }
                    addEntry(apk, entries, new ZipEntry(name));
                    Files.copy(file, apk);
                    apk.closeEntry();
                }
            }
            for (int i = 3; i < args.length; i++) {
                copyArchive(Path.of(args[i]), apk, entries, true);
            }
        }
    }

    private static void copyArchive(Path path, ZipOutputStream apk, Set<String> entries,
                                    boolean library) throws IOException {
        try (ZipFile source = new ZipFile(path.toFile())) {
            var contents = source.entries();
            while (contents.hasMoreElements()) {
                ZipEntry entry = contents.nextElement();
                String name = entry.getName();
                if (entry.isDirectory() || (library && skipLibraryEntry(path, name))) {
                    continue;
                }
                ZipEntry output = new ZipEntry(name);
                if (entry.getMethod() == ZipEntry.STORED) {
                    output.setMethod(ZipEntry.STORED);
                    output.setSize(entry.getSize());
                    output.setCrc(entry.getCrc());
                }
                addEntry(apk, entries, output);
                try (var input = source.getInputStream(entry)) {
                    input.transferTo(apk);
                }
                apk.closeEntry();
            }
        }
    }

    private static boolean skipLibraryEntry(Path jar, String name) throws IOException {
        String upper = name.toUpperCase(Locale.ROOT);
        if (upper.startsWith("META-INF/VERSIONS/") || name.startsWith("lib/")
                || name.endsWith(".so") || name.equals("AndroidManifest.xml")
                || name.equals("resources.arsc") || name.startsWith("res/")
                || name.matches("classes[0-9]*\\.dex")) {
            throw new IOException("Unsupported runtime JAR entry: " + jar + "!" + name);
        }
        return name.endsWith(".class") || upper.equals("META-INF/MANIFEST.MF")
                || upper.matches("META-INF/([^/]+\\.(SF|RSA|DSA|EC)|SIG-[^/]+)");
    }

    private static void addEntry(ZipOutputStream apk, Set<String> entries, ZipEntry entry)
            throws IOException {
        if (!entries.add(entry.getName())) {
            throw new IOException("Duplicate APK entry: " + entry.getName());
        }
        entry.setTimeLocal(java.time.LocalDateTime.of(2000, 1, 1, 0, 0));
        apk.putNextEntry(entry);
    }
}