CXX ?= g++
CXXFLAGS ?= -std=c++23 -O3 -march=native -Wall -Wextra -Wpedantic
LIB = loader.cpp solver.cpp
HEADERS = loader.hpp solver.hpp

all: build/tour build/tests

build/tour: main.cpp $(LIB) $(HEADERS) Makefile
	@mkdir -p build
	$(CXX) $(CXXFLAGS) -o $@ main.cpp $(LIB)

build/tests: tests/tests.cpp $(LIB) $(HEADERS) Makefile
	@mkdir -p build
	$(CXX) $(CXXFLAGS) -I. -o $@ tests/tests.cpp $(LIB)

test: build/tour build/tests
	./build/tests states.json
	./tests/cli_test.sh

clean:
	rm -rf build

.PHONY: all test clean
