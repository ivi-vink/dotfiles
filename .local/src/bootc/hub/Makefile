# Build the AlmaLinux-based "hub" bootc image and a bootable qcow2.
#
#   make secrets         decrypt secretfs/ into rootfs/ with sops
#   make build           build the bootable container image
#   make qcow2           build output/hub.qcow2 from the image
#   make virt-install    boot the qcow2 in a local libvirt VM
#   make run             run the image with podman, host network
#   make up/down         start/stop the RustFS backup test stack
#   make portforward     forward VM_HOST's 80/443 here, gpg-agent there
#   make trust-cert      trust VM_HOST's Traefik certificate on macOS
#   make install-remote  install rex and claude on VM_HOST
#   make install-exo     install the Exoscale CLI
#   make sos-upload      upload the qcow2 to Exoscale Object Storage, public
#   make sos-public/sos-private  set the uploaded object's ACL
#   make passwd          print a bcrypt hash for Traefik basic auth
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

# --- Traefik ----------------------------------------------------------------
# Self-signed wildcard certificate Traefik serves by default. It must be
# CA:FALSE: browsers reject a trusted root served as the server certificate.
CERT_DIR    ?= rootfs/etc/traefik/certs
CERT_DOMAIN ?= local.localhost
CERT_PUBLIC_DOMAIN ?= vinkies.net
VM_CERT_DIR ?= $(CERT_DIR:rootfs%=%)
CERT_DAYS   ?= 3650
BCRYPT_COST ?= 12

SECRET_DIR ?= secretfs
ROOTFS_DIR ?= rootfs

.PHONY: build qcow2 run up down virt-install portforward trust-cert \
	install-remote install-exo sos-upload sos-public sos-private passwd secrets clean

# Generated once, so a certificate clients already trust stays valid. The key
# is committed only sops-encrypted; delete $(SECRET_CERT_KEY) to rotate.
SECRET_CERT_KEY ?= $(SECRET_DIR)/$(CERT_DIR:rootfs/%=%)/root.key
$(SECRET_CERT_KEY):
	mkdir -p $(CERT_DIR) $(@D)
	(umask 077 && openssl req -x509 -newkey rsa:4096 -sha256 -nodes \
		-keyout $(CERT_DIR)/root.key \
		-out $(CERT_DIR)/root.crt \
		-days $(CERT_DAYS) \
		-subj "/CN=$(CERT_DOMAIN)" \
		-addext "subjectAltName=DNS:$(CERT_DOMAIN),DNS:*.$(CERT_DOMAIN),DNS:$(CERT_PUBLIC_DOMAIN),DNS:*.$(CERT_PUBLIC_DOMAIN)" \
		-addext "basicConstraints=critical,CA:FALSE" \
		-addext "keyUsage=critical,digitalSignature,keyEncipherment" \
		-addext "extendedKeyUsage=serverAuth")
	cp $(CERT_DIR)/root.key $@
	sops --encrypt --in-place $@ || { rm -f $@; exit 1; }

$(CERT_DIR)/root.key: $(SECRET_CERT_KEY)
	(umask 077 && sops --decrypt $< > $@)

build: $(CERT_DIR)/root.key
	$(PODMAN) build --platform $(PLATFORM) -f Containerfile -t $(IMAGE_NAME):$(IMAGE_TAG) .

output/blueprint.toml:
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
run:
	$(PODMAN) run --replace --rm --privileged --network host \
		$(addprefix --security-opt ,$(RUN_SECOPTS)) \
		--volume "$(CONTAINERS_STORAGE)":/var/lib/containers/storage \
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
	@tmp=$$(mktemp -t traefik-root) && trap 'rm -f "$$tmp"' EXIT; \
	$(SSH) $(SSH_DEST) cat $(VM_CERT_DIR)/root.crt > "$$tmp" && \
	bin/trust-cert "$$tmp"

install-remote:
	rex server install --yes --channel preview --label $(VM_NAME) ssh://$(SSH_DEST)
	$(SSH) $(SSH_DEST) 'curl -fsSL https://claude.ai/install.sh | bash'

install-exo:
	command -v exo || curl -fsSL https://raw.githubusercontent.com/exoscale/cli/master/install-latest.sh | sh

sos-upload:
	$(EXO) storage list | grep -q '$(SOS_BUCKET)' || \
		$(EXO) storage mb sos://$(SOS_BUCKET) --zone $(SOS_ZONE)
	$(EXO) storage upload --acl public-read \
		$(OUTPUT_DIR)/$(IMAGE_NAME).qcow2 \
		sos://$(SOS_BUCKET)/$(SOS_OBJECT)
	@echo "Public URL: $(SOS_URL)"

sos-public:
	$(EXO) storage setacl sos://$(SOS_BUCKET)/$(SOS_OBJECT) public-read

sos-private:
	$(EXO) storage setacl sos://$(SOS_BUCKET)/$(SOS_OBJECT) private

# Traefik basicAuth takes bcrypt, not argon2.
passwd:
	@htpasswd -niB -C $(BCRYPT_COST) user | cut -d: -f2-

# Decrypt secretfs/ into rootfs/ and gitignore the plaintext.
# Edit a secret with: sops edit secretfs/etc/<path>
secrets:
	@command -v sops >/dev/null || { echo "secrets: sops is not installed" >&2; exit 1; }
	@find $(SECRET_DIR) -type f | while read -r src; do \
		dst=$(ROOTFS_DIR)/$${src#$(SECRET_DIR)/}; \
		echo "$$src -> $$dst"; \
		mkdir -p "$${dst%/*}" && \
		(umask 077 && sops --decrypt "$$src" > "$$dst") || exit 1; \
		grep -qxF "/$$dst" .gitignore 2>/dev/null || echo "/$$dst" >> .gitignore; \
	done

clean:
	rm -rf $(OUTPUT_DIR)
