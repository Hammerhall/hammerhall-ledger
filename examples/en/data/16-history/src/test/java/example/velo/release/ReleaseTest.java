// src/test/java/example/velo/release/ReleaseTest.java
package example.velo.release;

import example.velo.Main;
import example.velo.gen.Profile;
import example.velo.passport.Passport;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.stream.Stream;

import static example.velo.io.Hashes.sha256;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class ReleaseTest {
    @TempDir
    Path dir;

    /** The files of a folder: name → checksum. */
    private static Map<String, String> sums(Path folder) throws IOException {
        Map<String, String> out = new TreeMap<>();
        try (Stream<Path> files = Files.list(folder)) {
            for (Path p : files.toList()) out.put(p.getFileName().toString(), sha256(p));
        }
        return out;
    }

    /** Two builds in a row give the same release: every file, down to the byte. */
    @Test
    void twoBuildsGiveTheSameRelease() throws IOException {
        Main.build(dir.resolve("first"), Profile.SMALL);
        Main.build(dir.resolve("second"), Profile.SMALL);

        assertThat(sums(dir.resolve("first"))).isEqualTo(sums(dir.resolve("second")))
                .containsKeys("LICENSE", "SOURCE.md", "manifest.json", "station.tsv.gz", "ride.tsv.gz.001");
    }

    /** The rides are stored in parts; joined, they are the very file recorded in the manifest. */
    @Test
    void partsGiveBackTheFileFromTheManifest() throws IOException {
        Manifest m = Main.build(dir, Profile.SMALL);
        // by name, not "the last one": the dataset keeps gaining tables
        Manifest.TableFile rides = m.files().stream().filter(f -> f.table().equals("ride")).findFirst()
                .orElseThrow();

        assertThat(rides.parts()).hasSizeGreaterThan(1);
        assertThat(dir.resolve("ride.tsv.gz")).doesNotExist();
        assertThat(sha256(Parts.join(dir.resolve("ride.tsv.gz")))).isEqualTo(rides.sha256());
    }

    /** Planted errors are the build log's business: the release texts name neither numbers nor kinds. */
    @Test
    void plantedSharesStayOutOfTheRelease() throws IOException {
        Main.build(dir, Profile.SMALL);

        for (String text : List.of("manifest.json", "SOURCE.md", "LICENSE")) {
            assertThat(Files.readString(dir.resolve(text)))
                    .doesNotContain("before start", "twice", "planted");
        }
    }

    @Test
    void oldFolderIsRefused() throws IOException {
        Files.writeString(dir.resolve("ride.tsv.gz.009"), "a part from the last build");

        assertThatThrownBy(() -> Main.build(dir, Profile.SMALL))
                .hasMessageStartingWith("folder not empty");
    }

    /** The last check refused: no manifest, and nobody will take an unfinished release for a finished one. */
    @Test
    void refusedReleaseHasNoManifest() throws IOException {
        Release release = new Release(dir, Parts.DEFAULT_LIMIT);
        Passport passport = Passport.read(Path.of(Passport.FILE));

        assertThatThrownBy(() -> release.finish(passport, Profile.SMALL, Main.SEED, (folder, manifest) -> {
            assertThat(folder.resolve("SOURCE.md")).exists(); // the check already sees the texts
            throw new IllegalStateException("a name was found");
        })).hasMessage("a name was found");

        assertThat(dir.resolve("manifest.json")).doesNotExist();
    }
}
