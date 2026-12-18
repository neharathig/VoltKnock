.PHONY: app universal run install uninstall clean

app:            ## Build build/VoltKnock.app for this Mac
	scripts/build-app.sh

universal:      ## Build for Apple Silicon and Intel
	UNIVERSAL=1 scripts/build-app.sh

run: app        ## Build and launch
	open build/VoltKnock.app

install: app    ## Copy to ~/Applications
	mkdir -p "$(HOME)/Applications"
	rm -rf "$(HOME)/Applications/VoltKnock.app"
	cp -R build/VoltKnock.app "$(HOME)/Applications/"
	@echo "Installed to ~/Applications/VoltKnock.app"

uninstall:
	rm -rf "$(HOME)/Applications/VoltKnock.app"

clean:
	rm -rf build
