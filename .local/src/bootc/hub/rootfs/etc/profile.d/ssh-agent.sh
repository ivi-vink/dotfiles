# Use the ssh-agent that 'make portforward' reverse-forwards, if it is up.
sock=/run/user/$(id -u)/gnupg/S.gpg-agent.ssh
[ -z "$SSH_AUTH_SOCK" ] && [ -S "$sock" ] && export SSH_AUTH_SOCK="$sock"
unset sock
