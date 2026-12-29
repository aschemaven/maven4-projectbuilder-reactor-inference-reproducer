# Reproducer: Maven 3 `ProjectBuilder` loses reactor-inferred versions (model 4.1.0)

Reproducer for [apache/maven#14444](https://github.com/apache/maven/issues/14444).

Model 4.1.0 lets a reactor leave out versions that Maven infers from the reactor, for example the version of a sibling in the root `<dependencyManagement>`.
The reactor build accepts this.
A plugin that builds a `MavenProject` for a reactor sibling through the Maven 3 `org.apache.maven.project.ProjectBuilder` fails to infer the same versions, because its fresh model builder session has no reactor mapping.
`cyclonedx-maven-plugin` does this for every dependency, logs `Unable to create Maven project for <gav> from repository.` and goes on, so the SBOM entries of the reactor's own modules lose license, description and external references while the build stays green.

## Layout

* `template/`: three modules `a`, `b` (depends on `a`) and `c` (depends on `b`); the root POM declares license, URL and SCM, manages `a` and `b`, and runs `cyclonedx-maven-plugin` in every module.
* `run.sh`: copies the template to `target/work-<case>/`, fills in the model version and whether the managed versions are explicit, builds it with an isolated local repository and checks that component `b` in `c/target/bom.xml` has its license and description.

## Usage

```bash
MVN=/path/to/apache-maven-4.0.0-rc-7/bin/mvn ./run.sh versionless   # 4.1.0, managed versions left out -> exit 1 (bug)
MVN=/path/to/apache-maven-4.0.0-rc-7/bin/mvn ./run.sh explicit      # 4.1.0, <version>${project.version}</version> -> exit 0
MVN=/path/to/apache-maven-3.9.16/bin/mvn ./run.sh explicit 4.0.0    # Maven 3 baseline -> exit 0
```

Exit code 0 means the metadata is present, 1 means it is missing (the bug), 2 means the build failed.
`CDX`, `GOAL` (`makeAggregateBom` or `makeBom`) and `PHASE` (`verify` or `install`) change the plugin version, goal and phase; extra arguments go to `mvn`.
The build log is `target/work-<case>/build.log`; add `-X` to see the swallowed `ModelBuilderException` ("'dependencies.dependency.version' ... is missing").

## Results (JDK 17, macOS)

| Maven | Model | Managed versions | Result |
|---|---|---|---|
| 3.9.16 | 4.0.0 | explicit | OK |
| 4.0.0-rc-7 | 4.1.0 | explicit | OK |
| 4.0.0-rc-7 | 4.1.0 | left out | **metadata missing**, 5 warnings |
| maven-4.0.x 0f074d4f32 | 4.1.0 | left out | **metadata missing** |
| master 71b9bde9fa | 4.1.0 | left out | OK, only because the model cache hands over the raw model of the reactor build |
| master 71b9bde9fa, `-Dmaven.cache.config='* { scope: none }'` | 4.1.0 | left out | **metadata missing** |
| master with the proposed fix | 4.1.0 | left out | OK, with and without cache |

`verify` or `install`, `-T4`, `makeBom` or `makeAggregateBom`, and cyclonedx 2.9.1 or 2.9.3 all give the same result.

Found while moving Apache Log4j 3.x to model 4.1.0 (apache/logging-log4j2#4567).
