#!/usr/bin/env bash
# spring maths, JS and C++; the shake detector
cd "$(dirname "$0")"; mkdir -p ../build
g++ -std=c++2b -O2 spring_vectors.cpp -o ../build/spring_vectors && ../build/spring_vectors > spring-vectors.json
g++ -std=c++2b -O2 shake.cpp -o ../build/shake && ../build/shake
QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen timeout 60 /usr/lib/qt6/bin/qmltestrunner -input tst_spring.qml 2>&1 | grep -E "FAIL|Totals"
