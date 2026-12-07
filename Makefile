.PHONY: test icon app dmg clean

test:
	swift test

icon:
	swift scripts/generate_icon.swift

app:
	./scripts/build_app.sh

dmg: app
	./scripts/package_dmg.sh

clean:
	rm -rf .build dist Resources/AppIcon.iconset
