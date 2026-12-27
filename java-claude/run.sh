#!/bin/sh
# Builds the program and runs it, passing all arguments through.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# Maven 3.9 on recent JDKs warns about its own use of Unsafe.
MAVEN_OPTS="${MAVEN_OPTS-} --sun-misc-unsafe-memory-access=allow" \
    mvn -B -q -f "$dir/pom.xml" -Dmaven.test.skip=true package >&2
# The serial collector keeps garbage collection from using extra cores.
exec java -XX:+UseSerialGC -Dtour.map="$dir/states.json" \
    -cp "$dir/target/tour.jar:$dir/target/lib/*" Main "$@"
