SHELL = /bin/bash
.DELETE_ON_ERROR:

SASS = node_modules/.bin/sass

target = ../../MacDown/Resources/Styles/GitHub-2020.css

all: $(target)

$(target): index.sass package-lock.json Makefile
	set -o pipefail; $(SASS) --load-path=node_modules $< | sed 's/\.markdown-body/body/g' > $@

clean:
	$(RM) $(target)

.PHONY: all clean
