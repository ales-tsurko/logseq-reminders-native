.PHONY: build install uninstall cert plugin icon

build:
	bash macos/scripts/build-app.sh release

install:
	bash macos/scripts/install.sh

uninstall:
	bash macos/scripts/uninstall.sh

cert:
	bash macos/scripts/create-signing-cert.sh

plugin:
	bash scripts/build-plugin.sh

icon:
	swift macos/scripts/make-icon.swift
