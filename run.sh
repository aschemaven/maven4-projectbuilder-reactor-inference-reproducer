#!/usr/bin/env bash
# Reproducer: a plugin that builds a reactor sibling through the Maven 3
# ProjectBuilder (here: cyclonedx-maven-plugin) loses that sibling's metadata
# when the 4.1.0 reactor leaves the managed versions out (reactor inference).
#
# Usage: ./run.sh <explicit|versionless> [model-version 4.0.0|4.1.0] [extra mvn args...]
#   MVN=/path/to/mvn  Maven to use (default: mvn on PATH)
#   CDX=2.9.1         cyclonedx-maven-plugin version
#   GOAL=makeAggregateBom|makeBom, PHASE=verify|install
# Exit code: 0 = metadata of "b" present in c/target/bom.xml, 1 = missing (bug), 2 = build failure.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
dm="${1:-versionless}"; mv="${2:-4.1.0}"; [ $# -gt 0 ] && shift; [ $# -gt 0 ] && shift
mvn="${MVN:-mvn}"; cdx="${CDX:-2.9.1}"; goal="${GOAL:-makeAggregateBom}"; phase="${PHASE:-verify}"
repo="$here/target/repository"
work="$here/target/work-$dm-$mv"
rm -rf "$work"; mkdir -p "$work"; cp -R "$here/template/." "$work/"
if [ "$mv" = 4.1.0 ]; then mods=subprojects; mod=subproject; else mods=modules; mod=module; fi
if [ "$dm" = versionless ]; then dmver=""; else dmver='<version>${project.version}</version>'; fi
export DMVER="$dmver" MV="$mv" MODS="$mods" MOD="$mod" GOAL_="$goal"
find "$work" -name pom.xml | while read -r f; do
  perl -pi -e 's/\@DMVER\@/$ENV{DMVER}/g; s/\@MV\@/$ENV{MV}/g; s/\@MODULES\@/$ENV{MODS}/g; s/\@MODULE\@/$ENV{MOD}/g; s/\@GOAL\@/$ENV{GOAL_}/g' "$f"
done
# never let a previously installed reactor artifact leak into the run
rm -rf "$repo/org/example/cdx"
log="$work/build.log"
"$mvn" -v | head -1
( cd "$work" && "$mvn" -B -e -Dmaven.repo.local="$repo" -Dcyclonedx.version="$cdx" "$@" "$phase" ) >"$log" 2>&1
rc=$?
warn=$(grep -c "Unable to create Maven project" "$log")
bom="$work/c/target/bom.xml"
if [ $rc -ne 0 ] || [ ! -f "$bom" ]; then echo "BUILD FAILURE (rc=$rc), see $log"; exit 2; fi
comp=$(awk '/<component /{buf="";inc=1} inc{buf=buf $0 "\n"} /<\/component>/{if(buf ~ /<name>b<\/name>/){print buf}; inc=0}' "$bom")
haslic=$(printf '%s' "$comp" | grep -c "Apache-2.0")
hasdesc=$(printf '%s' "$comp" | grep -c "Module B description")
if [ "$haslic" -gt 0 ] && [ "$hasdesc" -gt 0 ]; then
  echo "OK: license and description of b present in c/target/bom.xml (warnings: $warn)"; exit 0
else
  echo "BUG: license/description of b missing in c/target/bom.xml (warnings: $warn), see $bom and $log"; exit 1
fi
