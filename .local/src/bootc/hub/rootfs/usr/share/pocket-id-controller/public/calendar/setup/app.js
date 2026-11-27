// See index.html. Shows this server's real address in place of the placeholder.
"use strict";

for (const el of document.querySelectorAll(".host")) el.textContent = location.host;
for (const el of document.querySelectorAll(".url")) el.textContent = location.origin;
