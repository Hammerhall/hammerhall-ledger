// src/test/java/example/velo/passport/InputFilesTest.java
package example.velo.passport;

import example.velo.io.Hashes;
import example.velo.snapshot.Snapshot;
import example.velo.source.CalendarSource;
import example.velo.source.StationSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.zip.Deflater;
import java.util.zip.GZIPOutputStream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/** The input is a neighbor dataset: the Olkhovsk weather, release {@code weather-data-v1}. */
class InputFilesTest {
    private static final String WEATHER = "day\tt\n2026-06-01\t18\n";

    @TempDir
    Path dir;
    private Path file;

    @BeforeEach
    void neighbourIsReleased() throws IOException {
        file = dir.resolve("weather.tsv.gz");
        write(WEATHER, Deflater.DEFAULT_COMPRESSION);
    }

    private void write(String text, int level) throws IOException {
        try (OutputStream out = new GZIPOutputStream(Files.newOutputStream(file)) {
            {
                def.setLevel(level);
            }
        }) {
            out.write(text.getBytes(StandardCharsets.UTF_8));
        }
    }

    private static Passport passport(String sumLine) {
        return Passport.parse(List.of("inputs=weather", "input.weather.file=weather.tsv.gz", sumLine));
    }

    @Test
    void rightFilePasses() throws IOException {
        Passport p = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));

        assertThat(InputFiles.check(dir, p)).isEqualTo(1);
    }

    /** The neighbor was released again under the same name: it was 18 degrees, now it's 19. */
    @Test
    void releaseReplacedInPlaceIsNoticed() throws IOException {
        Passport p = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        write(WEATHER.replace("18", "19"), Deflater.DEFAULT_COMPRESSION);

        assertThatThrownBy(() -> InputFiles.check(dir, p))
                .hasMessageStartingWith("wrong input weather: passport");
    }

    /** The same data, compressed differently: the content checksum won't notice, the file checksum will. */
    @Test
    void contentSumSurvivesRecompression() throws IOException {
        Passport byContent = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        Passport byFile = passport("input.weather.sha256=" + Hashes.sha256(file));
        write(WEATHER, Deflater.NO_COMPRESSION);

        assertThat(InputFiles.check(dir, byContent)).isEqualTo(1);
        assertThatThrownBy(() -> InputFiles.check(dir, byFile)).hasMessageStartingWith("wrong input weather");
    }

    @Test
    void inputWithoutSumOrFileIsRefused() throws IOException {
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("input weather: the passport has no checksum");
        Files.delete(file);
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("input weather: no file weather.tsv.gz");
    }

    /** The passport of velo itself: the inputs are there, each with the checksum from its snapshot. */
    @Test
    void ownPassportMatchesTheSnapshot() throws IOException {
        Passport velo = Passport.read(Path.of(Passport.FILE));

        assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(2);
        assertThat(velo.inputs()).extracting(Passport.Input::sha256Tsv).containsExactly(
                Snapshot.load(StationSource.SNAPSHOT).sha256(),
                Snapshot.load(CalendarSource.SNAPSHOT).sha256());
    }
}
