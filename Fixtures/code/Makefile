# Specimen sheets
SHEETS := $(wildcard sheets/*.txt)
OUT ?= build

.PHONY: all clean

all: $(OUT)/index.txt

$(OUT)/index.txt: $(SHEETS)
	mkdir -p $(OUT)
	cat $^ > $@

clean:
	rm -rf $(OUT)
