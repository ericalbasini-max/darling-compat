# Construction du shim et des paquets .deb darling-lo-compat

.PHONY: all shim debs release test clean

all: shim

shim:
	bash src/build-shim.sh

debs:
	bash scripts/build-deb.sh

release:
	bash scripts/build-release.sh

test: shim
	@echo "Test de chargement du shim dans Darling..."
	@printf 'DYLD_INSERT_LIBRARIES=/Volumes/SystemRoot%s/build/libdarling-lo-compat.dylib /usr/bin/true\n' "$(CURDIR)" | darling shell

clean:
	rm -rf build dist
