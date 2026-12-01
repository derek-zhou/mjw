MIX_ENV=prod
RELEASE_NAME=mjw
RELEASE_TAG:=$(shell git tag | tail -n1)
RELEASE_TAG:=$(or $(RELEASE_TAG),0.0.0)
TARGET=_build/$(MIX_ENV)/rel/$(RELEASE_NAME)_$(RELEASE_TAG)

.ONESHELL:

release:
	-rm -rf _build/$(MIX_ENV)/rel/$(RELEASE_NAME)
	@MIX_ENV=$(MIX_ENV) mix release

.PHONY: release

$(TARGET): release
	-rm -rf $(TARGET)
	mv _build/$(MIX_ENV)/rel/$(RELEASE_NAME) $(TARGET)

production: $(TARGET)
	cd _build/$(MIX_ENV)/rel
	rsync -rptgoDzb $(RELEASE_NAME)_$(RELEASE_TAG) [2607:5500:3000:130d::2]:/var/app/stow/
#	find $(RELEASE_NAME)_$(RELEASE_TAG)/ -depth -print | cpio -oaLV | ssh -C roastidio.us 'cpio -imd -D /var/app/stow'
