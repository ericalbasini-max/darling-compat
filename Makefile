# Construction du shim global, du wrapper SystemConfiguration et des paquets .deb

.PHONY: all shim sc-wrapper debs release test clean

all: shim sc-wrapper

shim:
	bash src/build-shim.sh

sc-wrapper:
	bash src/build-sc-wrapper.sh

debs:
	bash scripts/build-deb.sh

release:
	bash scripts/build-release.sh

test: shim
	@echo "Test de chargement du shim global dans Darling..."
	@printf 'DYLD_INSERT_LIBRARIES=/Volumes/SystemRoot%s/build/libdarling-compat.dylib /usr/bin/true\n' "$(CURDIR)" | darling shell

clean:
	rm -rf build dist
