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

    /** Файлы папки: имя → сумма. */
    private static Map<String, String> sums(Path folder) throws IOException {
        Map<String, String> out = new TreeMap<>();
        try (Stream<Path> files = Files.list(folder)) {
            for (Path p : files.toList()) out.put(p.getFileName().toString(), sha256(p));
        }
        return out;
    }

    /** Две сборки подряд дают один и тот же выпуск — все файлы, до байта. */
    @Test
    void twoBuildsGiveTheSameRelease() throws IOException {
        Main.build(dir.resolve("first"), Profile.SMALL);
        Main.build(dir.resolve("second"), Profile.SMALL);

        assertThat(sums(dir.resolve("first"))).isEqualTo(sums(dir.resolve("second")))
                .containsKeys("LICENSE", "SOURCE.md", "manifest.json", "station.tsv.gz", "ride.tsv.gz.001");
    }

    /** Поездки лежат частями; склеили — файл тот самый, что записан в манифесте. */
    @Test
    void partsGiveBackTheFileFromTheManifest() throws IOException {
        Manifest m = Main.build(dir, Profile.SMALL);
        // по имени, а не «последняя»: таблиц в наборе прибавляется
        Manifest.TableFile rides = m.files().stream().filter(f -> f.table().equals("ride")).findFirst()
                .orElseThrow();

        assertThat(rides.parts()).hasSizeGreaterThan(1);
        assertThat(dir.resolve("ride.tsv.gz")).doesNotExist();
        assertThat(sha256(Parts.join(dir.resolve("ride.tsv.gz")))).isEqualTo(rides.sha256());
    }

    /** Заложенные ошибки — дело лога сборки: в текстах выпуска о них нет ни чисел, ни видов. */
    @Test
    void plantedSharesStayOutOfTheRelease() throws IOException {
        Main.build(dir, Profile.SMALL);

        for (String text : List.of("manifest.json", "SOURCE.md", "LICENSE")) {
            assertThat(Files.readString(dir.resolve(text)))
                    .doesNotContain("раньше начала", "дважды", "planted");
        }
    }

    @Test
    void oldFolderIsRefused() throws IOException {
        Files.writeString(dir.resolve("ride.tsv.gz.009"), "часть от прошлой сборки");

        assertThatThrownBy(() -> Main.build(dir, Profile.SMALL))
                .hasMessageStartingWith("папка выпуска не пуста");
    }

    /** Последняя проверка отказала — манифеста нет, и недособранный выпуск не примут за готовый. */
    @Test
    void refusedReleaseHasNoManifest() throws IOException {
        Release release = new Release(dir, Parts.DEFAULT_LIMIT);
        Passport passport = Passport.read(Path.of(Passport.FILE));

        assertThatThrownBy(() -> release.finish(passport, Profile.SMALL, Main.SEED, (folder, manifest) -> {
            assertThat(folder.resolve("SOURCE.md")).exists(); // тексты проверка уже видит
            throw new IllegalStateException("нашлось имя");
        })).hasMessage("нашлось имя");

        assertThat(dir.resolve("manifest.json")).doesNotExist();
    }
}
