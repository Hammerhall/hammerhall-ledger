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
 * The dataset's contract: passport, description, expectations, and code all say the same thing. Every
 * number and name written in words is checked against the code here: otherwise one edit makes it a lie.
 */
class VeloContractTest {
    private final Passport passport = Passport.read(Path.of(Passport.FILE));
    private final String source = Files.readString(Path.of("release", "SOURCE.md"));

    VeloContractTest() throws IOException {
        // the files are read once per test: the fields need a constructor that lets IOException through
    }

    @Test
    void passportSaysWhatTheCodeDoes() {
        assertThat(passport.get("version")).matches(passport.get("code") + "-data-v[0-9]+");
        assertThat(passport.get("license")).isEqualTo(InputCheck.VELO_RELEASE.spdx());
        assertThat(passport.list("profiles"))
                .containsExactlyElementsOf(Arrays.stream(Profile.values()).map(Profile::code).toList());
    }

    /** The files named in the description are exactly the schema's tables: none forgotten, none made up. */
    @Test
    void descriptionNamesEveryTable() {
        TreeSet<String> named = new TreeSet<>();
        Pattern.compile("`([a-z]+)\\.tsv\\.gz`").matcher(source).results()
                .forEach(m -> named.add(m.group(1)));

        assertThat(named).containsExactlyInAnyOrderElementsOf(
                VeloSchema.tables().stream().map(Table::name).toList());
    }

    /** The author of the stations is named word for word the way the input check requires. */
    @Test
    void descriptionNamesTheAuthor() {
        assertThat(source).contains(InputCheck.attribution(Snapshot.load(StationSource.SNAPSHOT).input()));
    }

    /** The sizes in the description are the ones in the expectations: people check them, not just code. */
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

    /** The "New in" section names exactly the tables that weren't in the first version. */
    @Test
    void descriptionNamesWhatIsNew() throws IOException {
        String old = Files.readString(Path.of("expected", "velo-data-v1-small.tsv"));
        String news = source.split("## New in " + passport.get("version") + "\n")[1].split("\n## ")[0];

        for (Table<?> t : VeloSchema.tables()) {
            boolean isNew = !old.contains("\n" + t.name() + "\t");
            assertThat(news.contains("`" + t.name() + "`")).as(t.name()).isEqualTo(isNew);
        }
    }

    /** The full run: rare cases live only here. */
    @Test
    void fullIsWhatTheRepositoryExpects(@TempDir Path dir) throws IOException {
        Manifest m = Main.build(dir, Profile.FULL);

        assertThat(Expected.text(m)).isEqualTo(Files.readString(Expected.file(m)));
    }

    /** A profile's expectations: table → its line, split into fields. */
    private Map<String, List<String>> expected(Profile profile) throws IOException {
        Path file = Path.of("expected", passport.get("version") + "-" + profile.code() + ".tsv");
        Map<String, List<String>> out = new HashMap<>();
        for (String line : Files.readAllLines(file)) out.put(line.split("\t")[0], List.of(line.split("\t")));
        return out;
    }
}
