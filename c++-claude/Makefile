CXX ?= g++
CXXFLAGS ?= -std=c++23 -O3 -march=native -Wall -Wextra -Wpedantic
override CXXFLAGS += -pthread

headers := loader.hpp solver.hpp

build/tour: main.cpp loader.cpp solver.cpp $(headers) Makefile | build
	$(CXX) $(CXXFLAGS) -o $@ $(filter %.cpp,$^)

build/tests: tests/tests.cpp loader.cpp solver.cpp $(headers) Makefile | build
	$(CXX) $(CXXFLAGS) -I. -o $@ $(filter %.cpp,$^)

build:
	mkdir -p build

.PHONY: test clean
test: build/tour build/tests
	./build/tests states.json
	./tests/cli_test.sh

clean:
	rm -rf build
