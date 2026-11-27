// See index.html. Shows this server's real address in place of the placeholder.
"use strict";

for (const el of document.querySelectorAll(".host")) el.textContent = location.host;
for (const el of document.querySelectorAll(".url")) el.textContent = location.origin;
// MagicDNS base_domain in /etc/headscale/config.yaml.
for (const el of document.querySelectorAll(".tailnet")) el.textContent = location.host.replace(/^headscale\./, "tailnet.");
