// src/test/java/example/velo/VeloContractTest.java
package example.velo;

import example.velo.gen.Profile;
import example.velo.passport.Passport;
import example.velo.release.Expected;
import example.velo.release.Manifest;
import example.velo.schema.Table;
import example.velo.schema.VeloSchema;
import example.velo.snapshot.Snapshot;
import example.velo.source.InputCheck;
import example.velo.source.StationSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeSet;
import java.util.regex.Pattern;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Договор набора: паспорт, описание, ожидания и код говорят одно и то же. Каждое число и имя, записанное
 * словами, сверяется здесь с кодом — иначе после первой же правки описание начнёт врать.
 */
class VeloContractTest {
    private final Passport passport = Passport.read(Path.of(Passport.FILE));
    private final String source = Files.readString(Path.of("release", "SOURCE.md"));

    VeloContractTest() throws IOException {
        // файлы читаются один раз на тест: полям нужен конструктор, который пропускает IOException
    }

    @Test
    void passportSaysWhatTheCodeDoes() {
        assertThat(passport.get("version")).matches(passport.get("code") + "-data-v[0-9]+");
        assertThat(passport.get("license")).isEqualTo(InputCheck.VELO_RELEASE.spdx());
        assertThat(passport.list("profiles"))
                .containsExactlyElementsOf(Arrays.stream(Profile.values()).map(Profile::code).toList());
    }

    /** Файлы, названные в описании, — ровно таблицы схемы: ни забытой, ни выдуманной. */
    @Test
    void descriptionNamesEveryTable() {
        TreeSet<String> named = new TreeSet<>();
        Pattern.compile("`([a-z]+)\\.tsv\\.gz`").matcher(source).results()
                .forEach(m -> named.add(m.group(1)));

        assertThat(named).containsExactlyInAnyOrderElementsOf(
                VeloSchema.tables().stream().map(Table::name).toList());
    }

    /** Автор станций назван слово в слово так, как этого требует проверка входа. */
    @Test
    void descriptionNamesTheAuthor() {
        assertThat(source).contains(InputCheck.attribution(Snapshot.load(StationSource.SNAPSHOT).input()));
    }

    /** Размеры в описании — те же, что в ожиданиях: их сверяет человек, а не только программа. */
    @Test
    void sizesInTheDescriptionAreReal() throws IOException {
        Map<String, List<String>> small = expected(Profile.SMALL);
        Map<String, List<String>> medium = expected(Profile.MEDIUM);
        Map<String, List<String>> full = expected(Profile.FULL);
        for (Table<?> t : VeloSchema.tables()) {
            String name = t.name();
            assertThat(source).contains("| `%s` | %s | %s | %s |".formatted(name, small.get(name).get(1),
                    medium.get(name).get(1), full.get(name).get(1)));
        }
        for (String same : List.of("station", "bike", "home", "calendar", "message")) {
            assertThat(small.get(same)).isEqualTo(full.get(same)).isEqualTo(medium.get(same));
        }
    }

    /** «Что нового» называет ровно те таблицы, которых не было в первой версии. */
    @Test
    void descriptionNamesWhatIsNew() throws IOException {
        String old = Files.readString(Path.of("expected", "velo-data-v1-small.tsv"));
        String news = source.split("## Что нового в " + passport.get("version") + "\n")[1].split("\n## ")[0];

        for (Table<?> t : VeloSchema.tables()) {
            boolean isNew = !old.contains("\n" + t.name() + "\t");
            assertThat(news.contains("`" + t.name() + "`")).as(t.name()).isEqualTo(isNew);
        }
    }

    /** Полный прогон: редкие случаи живут только здесь. */
    @Test
    void fullIsWhatTheRepositoryExpects(@TempDir Path dir) throws IOException {
        Manifest m = Main.build(dir, Profile.FULL);

        assertThat(Expected.text(m)).isEqualTo(Files.readString(Expected.file(m)));
    }

    /** Ожидания профиля: таблица → её строка, разбитая на поля. */
    private Map<String, List<String>> expected(Profile profile) throws IOException {
        Path file = Path.of("expected", passport.get("version") + "-" + profile.code() + ".tsv");
        Map<String, List<String>> out = new HashMap<>();
        for (String line : Files.readAllLines(file)) out.put(line.split("\t")[0], List.of(line.split("\t")));
        return out;
    }
}
