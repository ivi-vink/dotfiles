# Build the AlmaLinux-based "hub" bootc image and a bootable qcow2.
#
#   make age-key         generate the hub's age key and rekey secretfs/ to it
#   make rekey           re-encrypt secretfs/ to the recipients in .sops.yaml
#   make install-age-key put the hub's age key on VM_HOST
#   make backup-key      export the backup encryption key into rootfs/
#   make build           build the bootable container image
#   make qcow2           build output/hub.qcow2 from the image
#   make virt-install    boot the qcow2 in a local libvirt VM
#   make run             run the image with podman as *.local.localhost
#   make up/down         start/stop the RustFS backup test stack
#   make portforward     forward VM_HOST's 80/443 here, gpg-agent there
#   make trust-cert      trust the hub's local CA on macOS
#   make install-remote  install rex and claude on VM_HOST
#   make install-exo     install the Exoscale CLI
#   make template        upload the qcow2 to Exoscale and register an instance template
#   make deploy          make template, start an Exoscale instance from it, install the age key
#   make passwd          print a bcrypt hash for Traefik basic auth
#   make yubikey-clear   delete the YubiKey's passkeys for CERT_DOMAIN
#   make clean           remove build output
#
# Override variables on the command line, e.g. make PODMAN='sudo podman' qcow2

# --- Image ------------------------------------------------------------------
IMAGE_NAME ?= hub
IMAGE_TAG  ?= latest
IMAGE_REF  ?= localhost/$(IMAGE_NAME):$(IMAGE_TAG)
PLATFORM   ?= linux/amd64
ARCH       ?= x86_64

PODMAN             ?= podman
# The site repo (design/primitives/site.md). hub-ctrl-man/gleam.toml pins its
# site controller from here, so build passes it as the build context "site".
# run and compose.yaml mount it read-only at /var/srv/site, the default
# SITE_REPO in rootfs/etc/hub-ctrl-man/site.env.
SITE_REPO          ?= $(HOME)/.local/src/site
COMPOSE            ?= $(PODMAN) compose
CONTAINERS_STORAGE ?= /var/lib/containers/storage
IMAGE_BUILDER      ?= ghcr.io/osbuild/image-builder:latest
OUTPUT_DIR         ?= output
# bin/image-builder reads these from the environment.
export PODMAN CONTAINERS_STORAGE OUTPUT_DIR IMAGE_BUILDER

# --- Host -------------------------------------------------------------------
# The machine running the image. For the local libvirt VM:
#   make portforward VM_HOST=$(virsh -q domifaddr hub-bootc | awk '{print $4}' | cut -d/ -f1)
# VM_USER defaults to whatever ~/.ssh/config says for VM_HOST.
VM_NAME    ?= $(IMAGE_NAME)-bootc
VM_HOST    ?= 91.92.141.13
VM_USER    ?=
OS_VARIANT ?= almalinux9
SSH        ?= ssh
SSH_DEST   ?= $(if $(VM_USER),$(VM_USER)@)$(VM_HOST)

PORT_HTTP  ?= 8080
PORT_HTTPS ?= 8443
PF_ANCHOR  ?= com.apple/local-dev.local.localhost

# ssh needs an absolute remote socket path; the default is root's.
GNUPGHOME      ?= $(HOME)/.gnupg
GPG            ?= gpg
GPG_AGENT_SOCK ?= $(GNUPGHOME)/S.gpg-agent.extra
VM_GPG_SOCK    ?= /run/user/0/gnupg/S.gpg-agent
# ssh-agent too, at the path rootfs/etc/profile.d/ssh-agent.sh exports.
SSH_AGENT_SOCK    ?= $(GNUPGHOME)/S.gpg-agent.ssh
VM_SSH_AGENT_SOCK ?= /run/user/0/gnupg/S.gpg-agent.ssh

# --- Exoscale Object Storage ------------------------------------------------
# Configure credentials once with: exo config
EXO        ?= exo
SOS_BUCKET ?= $(IMAGE_NAME)-bootc
SOS_ZONE   ?= ch-gva-2
SOS_OBJECT ?= $(IMAGE_NAME).qcow2
SOS_URL    ?= https://sos-$(SOS_ZONE).exo.io/$(SOS_BUCKET)/$(SOS_OBJECT)
TEMPLATE   ?= $(IMAGE_NAME)
INSTANCE_TYPE ?= standard.small
# Created on first deploy with ssh, http and https open to the world.
SECURITY_GROUP ?= $(IMAGE_NAME)
# An existing Exoscale SSH key; without one exo registers a throwaway key per instance.
SSH_KEY ?= yubikey

# --- Traefik ----------------------------------------------------------------
# A local CA signs the wildcard certificate Traefik serves by default. The
# image trusts the CA (update-ca-trust in the Containerfile), so in-container
# OIDC discovery verifies; `make trust-cert` trusts it on macOS. A
# self-signed leaf cannot be its own trust anchor (OpenSSL and Go reject it),
# and a CA cannot be served: browsers reject a root as the server certificate.
# The CA key lives outside secretfs/ so it never goes into the image.
CERT_DIR    ?= rootfs/etc/traefik/certs
CERT_DOMAIN ?= local.localhost
CERT_PUBLIC_DOMAIN ?= vinkies.net
# Dev domain of the tailnet-only routes; Let's Encrypt cannot issue for it, so
# they fall back to the local-CA certificate (rootfs/etc/traefik/config/tls.yaml).
CERT_PRIVATE_DOMAIN ?= local.private
# Apple rejects TLS server certificates valid for more than 825 days.
CERT_DAYS   ?= 825
CA_KEY      ?= ca/ca.key
CA_CERT     ?= rootfs/etc/pki/ca-trust/source/anchors/hub-ca.crt
CA_DAYS     ?= 7300
BCRYPT_COST ?= 12

# --- YubiKey ----------------------------------------------------------------
# make yubikey-clear CERT_DOMAIN=$(CERT_PUBLIC_DOMAIN) clears the production passkeys.
YKMAN ?= mise exec pipx:yubikey-manager -- ykman

SECRET_DIR ?= secretfs

# --- Secrets ----------------------------------------------------------------
# secretfs/ (a mirror of /) is baked into the image sops-encrypted;
# hub-secrets.service decrypts it at boot with the hub's age key at
# HUB_AGE_KEY. The key is committed only sops-encrypted to the PGP key
# (.sops.yaml, ca/ rule) and never enters the build context (.containerignore).
# Edit a secret with: sops edit secretfs/etc/<path>
AGE_KEY     ?= ca/hub-age.key
HUB_AGE_KEY ?= /etc/hub/age.key

# The [E] subkey duplicity encrypts the hub's backups to (ENCRYPT_KEY in
# secretfs/etc/duplicity/backup.env), the one secretfs/ is encrypted to in
# .sops.yaml; the trailing ! exports that subkey only. Restores need the YubiKey.
BACKUP_KEY      ?= 2DC703F3C6A10B29FA5FF66A086EBC0D7040B10B!
BACKUP_KEY_FILE ?= rootfs/etc/duplicity/backup-key.asc

.PHONY: build qcow2 run up down virt-install portforward trust-cert firewall \
	install-remote install-exo template deploy passwd yubikey-clear \
	age-key rekey install-age-key backup-key clean

# Generated once; its public key fills the age: line of the secretfs/ rule
# in .sops.yaml, and secretfs/ is re-encrypted to it.
$(AGE_KEY):
	@command -v age-keygen >/dev/null || { echo "$@: age-keygen is not installed" >&2; exit 1; }
	mkdir -p $(@D)
	(umask 077 && age-keygen -o $@)
	pub=$$(age-keygen -y $@) && sed -i "s|^\( *\)# *age:.*|\1age: $$pub|; s|^\( *\)age:.*|\1age: $$pub|" .sops.yaml
	sops --encrypt --in-place $@ || { rm -f $@; exit 1; }
	$(MAKE) rekey

age-key: $(AGE_KEY)

rekey:
	find $(SECRET_DIR) -type f -exec sops updatekeys --yes {} \;

# $(call install_age_key,DEST) puts the hub's age key on DEST over ssh.
install_age_key = sops --decrypt $(AGE_KEY) | $(SSH) $(1) \
	'mkdir -p $(dir $(HUB_AGE_KEY)) && (umask 077 && cat > $(HUB_AGE_KEY)) && \
	systemctl restart hub-secrets && systemd-tmpfiles --create'

install-age-key: $(AGE_KEY)
	$(call install_age_key,$(SSH_DEST))

# Public, so committed and baked; duplicity-backup imports it on every run.
# Re-run after extending the subkey's expiry.
backup-key:
	GNUPGHOME='$(GNUPGHOME)' $(GPG) --armor --export-options export-minimal \
		--export '$(BACKUP_KEY)' > $(BACKUP_KEY_FILE)
	test -s $(BACKUP_KEY_FILE)

# make run mounts it as the container's HUB_AGE_KEY.
$(OUTPUT_DIR)/age.key: $(AGE_KEY)
	mkdir -p $(@D)
	(umask 077 && sops --decrypt $< > $@)

# Generated once, so a CA clients already trust stays valid. The key is
# committed only sops-encrypted; delete $(CA_KEY) and $(SECRET_CERT_KEY) to
# rotate. nameConstraints limit what the CA can vouch for to the hub's domains.
$(CA_KEY):
	mkdir -p $(@D) $(dir $(CA_CERT))
	(umask 077 && openssl req -x509 -newkey rsa:4096 -sha256 -nodes \
		-keyout $@ \
		-out $(CA_CERT) \
		-days $(CA_DAYS) \
		-subj "/CN=hub local CA" \
		-addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
		-addext "keyUsage=critical,keyCertSign,cRLSign" \
		-addext "nameConstraints=critical,permitted;DNS:$(CERT_DOMAIN),permitted;DNS:$(CERT_PUBLIC_DOMAIN),permitted;DNS:$(CERT_PRIVATE_DOMAIN)")
	sops --encrypt --in-place $@ || { rm -f $@; exit 1; }

# Delete $(SECRET_CERT_KEY) to issue a new certificate (at the latest every
# CERT_DAYS). Order-only on the CA: a fresh checkout's mtimes must not reissue.
# Never CERT_PUBLIC_DOMAIN: Traefik requests no Let's Encrypt certificate for a
# name a configured certificate already covers, the default one included.
SECRET_CERT_KEY ?= $(SECRET_DIR)/$(CERT_DIR:rootfs/%=%)/server.key
$(SECRET_CERT_KEY): | $(CA_KEY)
	mkdir -p $(CERT_DIR) $(@D)
	ca_key=$$(mktemp) && trap 'rm -f "$$ca_key"' EXIT && \
	sops --decrypt $(CA_KEY) > "$$ca_key" && \
	(umask 077 && openssl req -x509 -newkey rsa:4096 -sha256 -nodes \
		-CA $(CA_CERT) -CAkey "$$ca_key" \
		-keyout $@ \
		-out $(CERT_DIR)/server.crt \
		-days $(CERT_DAYS) \
		-subj "/CN=$(CERT_DOMAIN)" \
		-addext "subjectAltName=DNS:$(CERT_DOMAIN),DNS:*.$(CERT_DOMAIN),DNS:*.$(CERT_PRIVATE_DOMAIN)" \
		-addext "basicConstraints=critical,CA:FALSE" \
		-addext "keyUsage=critical,digitalSignature,keyEncipherment" \
		-addext "extendedKeyUsage=serverAuth")
	sops --encrypt --in-place $@ || { rm -f $@; exit 1; }

build: $(SECRET_CERT_KEY)
	$(PODMAN) build --platform $(PLATFORM) --build-context site=$(SITE_REPO) \
		-f Containerfile -t $(IMAGE_NAME):$(IMAGE_TAG) .

output/blueprint.toml: bin/blueprint
	bin/blueprint > output/blueprint.toml

qcow2: build output/blueprint.toml
	mkdir -p $(OUTPUT_DIR)
	bin/image-builder \
		build \
			--blueprint /output/blueprint.toml \
			--bootc-ref $(IMAGE_REF) \
			--arch $(ARCH) \
			--output-dir /output \
			--output-name $(IMAGE_NAME) \
			qcow2

# --privileged: the units' systemd sandboxing and nested podman
# (homepage.service) need a booted VM's capabilities. Host storage is
# mounted because overlayfs cannot stack on the container's overlayfs root.
RUN_FLAGS   ?=
RUN_SECOPTS ?= label=disable
# Dev mode: the hub runs as $(RUN_DOMAIN) instead of the baked HUB_DOMAIN
# (rootfs/etc/hub.env), so sign-in works from this machine's browser without
# touching DNS. make run RUN_DOMAIN=$(CERT_PUBLIC_DOMAIN) runs as production.
# The names also go into /etc/hosts: in-container OIDC discovery
# (oauth2-proxy -> https://id.$(RUN_DOMAIN)) must reach the local Traefik, and
# glibc's own *.localhost answer is ::1 only and unseen by static Go binaries.
# shortcut: --add-host takes no wildcards, add a name here when a route is added.
RUN_DOMAIN  ?= $(CERT_DOMAIN)
RUN_HOSTS   ?= id hub vikunja headscale calendar blog
# Tailnet-only names (vault.$(RUN_PRIVATE_DOMAIN)) resolve through MagicDNS to
# the hub's tailnet address, so they must not be *.localhost: clients answer
# those themselves and never ask MagicDNS. Production: private.$(CERT_PUBLIC_DOMAIN).
RUN_PRIVATE_DOMAIN ?= $(CERT_PRIVATE_DOMAIN)
# Pocket ID's state (users, passkeys, static API key) is kept in
# $(OUTPUT_DIR)/pocket-id across runs, so a dev passkey survives --rm;
# make clean (or deleting that directory) starts from an empty instance.
# StateDirectory= chowns it to the in-container pocket-id user on start.
run: $(OUTPUT_DIR)/age.key
	mkdir -p $(OUTPUT_DIR)/pocket-id
	printf 'HUB_DOMAIN=%s\nHUB_PRIVATE_DOMAIN=%s\n' $(RUN_DOMAIN) $(RUN_PRIVATE_DOMAIN) > $(OUTPUT_DIR)/hub.env
	$(PODMAN) run --replace --rm --privileged --network host \
		$(addprefix --security-opt ,$(RUN_SECOPTS)) \
		$(foreach h,$(RUN_HOSTS),--add-host $(h).$(RUN_DOMAIN):127.0.0.1) \
		--volume "$(CURDIR)/$(OUTPUT_DIR)/hub.env":/etc/hub.env:ro \
		--volume "$(CURDIR)/$(OUTPUT_DIR)/age.key":$(HUB_AGE_KEY):ro \
		--volume "$(CURDIR)/$(OUTPUT_DIR)/pocket-id":/var/lib/pocket-id \
		--volume "$(CONTAINERS_STORAGE)":/var/lib/containers/storage \
		--volume "$(SITE_REPO)":/var/srv/site:ro \
		--name $(IMAGE_NAME) $(RUN_FLAGS) $(IMAGE_NAME):$(IMAGE_TAG)

up:
	$(COMPOSE) up -d

down:
	$(COMPOSE) down

virt-install: qcow2
	sudo virt-install \
		--name $(VM_NAME) \
		--cpu host \
		--vcpus 6 \
		--memory 7920 \
		--import --disk $(OUTPUT_DIR)/$(IMAGE_NAME).qcow2 \
		--boot uefi \
		--noreboot \
		--noautoconsole \
		--os-variant $(OS_VARIANT) \
		--network network=default

# ssh listens on PORT_HTTP/PORT_HTTPS; on macOS pf redirects lo0:80/443 to
# them. pf anchors are lost on reboot or `pfctl -F all`: re-run to restore.
# inet6 rules too, since *.localhost resolves to ::1 first.
portforward:
ifeq ($(shell uname -s),Darwin)
	@sudo pfctl -E -f /etc/pf.conf
	@printf '%s\n' \
		'rdr pass on lo0 inet  proto tcp from any to any port 80  -> 127.0.0.1 port $(PORT_HTTP)' \
		'rdr pass on lo0 inet  proto tcp from any to any port 443 -> 127.0.0.1 port $(PORT_HTTPS)' \
		'rdr pass on lo0 inet6 proto tcp from any to any port 80  -> ::1 port $(PORT_HTTP)' \
		'rdr pass on lo0 inet6 proto tcp from any to any port 443 -> ::1 port $(PORT_HTTPS)' | \
		sudo pfctl -a '$(PF_ANCHOR)' -f -
endif
	@if test -S "$(GPG_AGENT_SOCK)"; then \
		$(SSH) $(SSH_DEST) 'mkdir -p $$(dirname "$(VM_GPG_SOCK)")'; \
		GNUPGHOME='$(GNUPGHOME)' $(GPG) --export | $(SSH) $(SSH_DEST) gpg --import; \
		GNUPGHOME='$(GNUPGHOME)' $(GPG) --export-ownertrust | $(SSH) $(SSH_DEST) gpg --import-ownertrust; \
		$(SSH) $(SSH_DEST) 'grep -qx no-autostart ~/.gnupg/gpg.conf 2>/dev/null || echo no-autostart >> ~/.gnupg/gpg.conf; gpgconf --kill gpg-agent'; \
		gpg_fwd='-R $(VM_GPG_SOCK):$(GPG_AGENT_SOCK)'; \
	else \
		echo "portforward: $(GPG_AGENT_SOCK) is not a socket; skipping gpg-agent" >&2; \
	fi; \
	if test -S "$(SSH_AGENT_SOCK)"; then \
		$(SSH) $(SSH_DEST) 'mkdir -p $$(dirname "$(VM_SSH_AGENT_SOCK)") && cat > /etc/profile.d/ssh-agent.sh' \
			< rootfs/etc/profile.d/ssh-agent.sh; \
		ssh_fwd='-R $(VM_SSH_AGENT_SOCK):$(SSH_AGENT_SOCK)'; \
	fi; \
	$(SSH) -N -o ExitOnForwardFailure=yes \
		-L $(PORT_HTTP):localhost:80 \
		-L $(PORT_HTTPS):localhost:443 \
		-L 9001:localhost:9001 \
		$$gpg_fwd $$ssh_fwd \
		$(SSH_DEST)

trust-cert:
	bin/trust-cert $(CA_CERT)

# make run uses --network host, so tailscale0 lands in the host's firewalld
# default zone, which rejects tailnet clients reaching Traefik
# (vault.$(RUN_PRIVATE_DOMAIN)). Runtime only: a firewalld reload undoes it.
# The image has no firewalld; this is for the dev host only.
firewall:
	sudo firewall-cmd --zone=trusted --change-interface=tailscale0

install-remote:
	rex server install --yes --channel preview --label $(VM_NAME) ssh://$(SSH_DEST)
	$(SSH) $(SSH_DEST) 'curl -fsSL https://claude.ai/install.sh | bash'

install-exo:
	command -v exo || curl -fsSL https://raw.githubusercontent.com/exoscale/cli/master/install-latest.sh | sh

# Exoscale downloads the template from SOS_URL, so the object is public-read
# until the template registers, then private again. Older private templates
# named TEMPLATE are deleted once the new one registers.
template:
	$(EXO) storage list | grep -q '$(SOS_BUCKET)' || \
		$(EXO) storage mb sos://$(SOS_BUCKET) --zone $(SOS_ZONE)
	$(EXO) storage upload --acl public-read \
		$(OUTPUT_DIR)/$(IMAGE_NAME).qcow2 \
		sos://$(SOS_BUCKET)/$(SOS_OBJECT)
	id=$$($(EXO) compute instance-template register '$(TEMPLATE)' $(SOS_URL) \
		$$(md5sum $(OUTPUT_DIR)/$(IMAGE_NAME).qcow2 | cut -d' ' -f1) \
		--zone $(SOS_ZONE) --build $$(date -u +%Y%m%dT%H%M%SZ) \
		-O text --output-template '{{.ID}}') && echo "registered $$id" && \
	$(EXO) storage setacl sos://$(SOS_BUCKET)/$(SOS_OBJECT) private && \
	$(EXO) compute instance-template list --visibility private --zone $(SOS_ZONE) \
		-O text --output-template '{{.ID}} {{.Name}}' | \
	awk -v name='$(TEMPLATE)' -v keep="$$id" \
		'{ id = $$1; sub(/^[^ ]+ /, "") } $$0 == name && id != keep { print id }' | \
	xargs -r -n1 $(EXO) compute instance-template delete --force --zone $(SOS_ZONE)

# Logs in as root with the key bin/blueprint baked in; install-age-key needs
# root to write HUB_AGE_KEY and restart hub-secrets.
deploy: template $(AGE_KEY)
	$(EXO) compute security-group show '$(SECURITY_GROUP)' >/dev/null 2>&1 || { \
		$(EXO) compute security-group create '$(SECURITY_GROUP)' && \
		for port in 22 80 443; do \
			$(EXO) compute security-group rule add '$(SECURITY_GROUP)' \
				--protocol tcp --port $$port --network 0.0.0.0/0 || exit 1; \
		done; }
	ip=$$($(EXO) compute instance create '$(VM_NAME)' \
		--template '$(TEMPLATE)' --template-visibility private \
		--instance-type $(INSTANCE_TYPE) --security-group '$(SECURITY_GROUP)' --ssh-key '$(SSH_KEY)' \
		--zone $(SOS_ZONE) -O text --output-template '{{.IPAddress}}') && \
	echo "$(VM_NAME) is at $$ip, waiting for ssh" && \
	tries=60 && until $(SSH) -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new root@$$ip true 2>/dev/null; do \
		tries=$$((tries - 1)); test $$tries -gt 0 || { echo "deploy: no ssh on $$ip" >&2; exit 1; }; sleep 5; \
	done && \
	$(call install_age_key,root@$$ip)

# Traefik basicAuth takes bcrypt, not argon2.
passwd:
	@htpasswd -niB -C $(BCRYPT_COST) user | cut -d: -f2-

# Deletes every passkey whose RP ID is CERT_DOMAIN or a subdomain of it,
# after one confirmation. The PIN is asked once and passed to each ykman call.
yubikey-clear:
	@printf 'YubiKey FIDO PIN: ' && stty -echo && read -r pin; stty echo; echo; \
	creds=$$($(YKMAN) fido credentials list --csv --pin "$$pin" | \
		awk -F, -v d='$(CERT_DOMAIN)' 'NR > 1 && ($$2 == d || substr($$2, length($$2) - length(d)) == "." d)') || exit 1; \
	test -n "$$creds" || { echo "yubikey-clear: no passkeys for $(CERT_DOMAIN)"; exit 0; }; \
	echo "$$creds" | cut -d, -f2-4; \
	printf 'Delete these passkeys? [y/N] ' && read -r ok && test "$$ok" = y || exit 1; \
	echo "$$creds" | cut -d, -f1 | while read -r id; do \
		$(YKMAN) fido credentials delete --force --pin "$$pin" "$$id" || exit 1; \
	done

clean:
	rm -rf $(OUTPUT_DIR)
