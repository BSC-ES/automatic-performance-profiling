# Build TOY; EXTRAE=1 enables function instrumentation for tracing.

CXXFLAGS ?= -O2 -std=c++17 -Wall -Wextra
EXTRAE ?= 0

# make's built-in default is g++; use the MPI wrapper instead.
ifeq ($(origin CXX),default)
CXX := mpicxx
endif

ifeq ($(EXTRAE),1)
# Extrae resolves the function addresses through the symbol table
override CXXFLAGS += -g -finstrument-functions
endif

TARGET = toy

all: $(TARGET)

$(TARGET): toy.cpp
	$(CXX) $(CXXFLAGS) $< -o $@

clean:
	rm -f $(TARGET) *.o

.PHONY: all clean
