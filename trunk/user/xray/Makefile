THISDIR = $(shell pwd)
# Xray is compiled from source (CI builds it first into bin/xray).
# The old prebuilt binary in this directory is no longer used.
Xray_VERSION := 26.12.22
Xray_URL := https://codeload.github.com/XTLS/Xray-core/tar.gz/v$(Xray_VERSION)
Xray_dir = xray-core/Xray-core-$(Xray_VERSION)/main

all:
	@if [ -f $(THISDIR)/bin/xray ]; then \
		echo "Using prebuilt-by-CI Xray: $$(ls -lh $(THISDIR)/bin/xray)"; \
	else \
		$(MAKE) download_xray build_extract build_Xray; \
	fi

download_xray:
	( if [ ! -f $(THISDIR)/Xray-core-$(Xray_VERSION).tar.gz ]; then \
	curl --create-dirs -L $(Xray_URL) -o $(THISDIR)/Xray-core-$(Xray_VERSION).tar.gz ; \
	fi )

build_extract:
	mkdir -p $(THISDIR)/xray-core
	mkdir -p $(THISDIR)/bin
	( if [ ! -d $(THISDIR)/xray-core/Xray-core-$(Xray_VERSION) ]; then \
	rm -rf $(THISDIR)/xray-core/* ; \
	tar zxfv $(THISDIR)/Xray-core-$(Xray_VERSION).tar.gz -C $(THISDIR)/xray-core ; \
	fi )

build_Xray:
	( cd $(THISDIR)/$(Xray_dir); \
	CGO_ENABLED=0 GOOS=linux GOARCH=mipsle GOMIPS=softfloat \
	go build -trimpath -ldflags "-s -w -buildid=" -o $(THISDIR)/bin/xray; \
	)

clean:
	rm -rf $(THISDIR)/xray-core
	rm -rf $(THISDIR)/bin

romfs:
	$(ROMFSINST) -p +x $(THISDIR)/bin/xray /usr/bin/v2ray
	$(ROMFSINST) -p +x $(THISDIR)/xray_custom.sh /usr/bin/xray_custom.sh
