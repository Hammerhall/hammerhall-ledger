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

/** Вход — набор-сосед: погода Ольховска, выпуск {@code weather-data-v1}. */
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

    /** Сосед вышел заново под прежним именем: было 18 градусов, стало 19. */
    @Test
    void releaseReplacedInPlaceIsNoticed() throws IOException {
        Passport p = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        write(WEATHER.replace("18", "19"), Deflater.DEFAULT_COMPRESSION);

        assertThatThrownBy(() -> InputFiles.check(dir, p))
                .hasMessageStartingWith("вход weather не тот: в паспорте");
    }

    /** Те же данные, другое сжатие: сумма содержимого не заметит, сумма файла — заметит. */
    @Test
    void contentSumSurvivesRecompression() throws IOException {
        Passport byContent = passport("input.weather.sha256_tsv=" + Hashes.sha256Tsv(file));
        Passport byFile = passport("input.weather.sha256=" + Hashes.sha256(file));
        write(WEATHER, Deflater.NO_COMPRESSION);

        assertThat(InputFiles.check(dir, byContent)).isEqualTo(1);
        assertThatThrownBy(() -> InputFiles.check(dir, byFile)).hasMessageStartingWith("вход weather не тот");
    }

    @Test
    void inputWithoutSumOrFileIsRefused() throws IOException {
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("вход weather: в паспорте нет суммы");
        Files.delete(file);
        assertThatThrownBy(() -> InputFiles.check(dir, passport("code=velo")))
                .hasMessage("вход weather: нет файла weather.tsv.gz");
    }

    /** Паспорт самого velo: входы на месте, и сумма каждого — та же, что в описании снимка. */
    @Test
    void ownPassportMatchesTheSnapshot() throws IOException {
        Passport velo = Passport.read(Path.of(Passport.FILE));

        assertThat(InputFiles.check(Path.of(""), velo)).isEqualTo(2);
        assertThat(velo.inputs()).extracting(Passport.Input::sha256Tsv).containsExactly(
                Snapshot.load(StationSource.SNAPSHOT).sha256(),
                Snapshot.load(CalendarSource.SNAPSHOT).sha256());
    }
}
