# gpg-agent

Applies some fixes for some common issues encountered with [GPG's gpg-agent](https://www.gnupg.org/documentation/manuals/gnupg/).

More specifically, this plugin:

- Sets the `GPG_TTY` environment variable to the current terminal when the plugin loads.
- Configures `SSH_AUTH_SOCK` and `SSH_AGENT_PID` if `gpg-agent` is your SSH agent.
  By default the plugin checks whether `enable-ssh-support` is turned on, as well
  as an inherited gpg-agent socket or `gnupg_SSH_AUTH_SOCK_by` marker. The
  [`ssh-support` setting](#settings) lets you say so yourself.
- Registers a `preexec` hook that updates the agent's tty before each
  interactive command when SSH integration is active.

To use it, add `gpg-agent` to the `plugins` array of your `.zshrc` file:

```zsh
plugins=(... gpg-agent)
```

## Settings

Every time a shell starts, the plugin checks whether SSH integration is in use.
It looks for `enable-ssh-support` in `gpgconf --list-options gpg-agent`, an
inherited `gnupg_SSH_AUTH_SOCK_by` marker, or an `SSH_AUTH_SOCK` matching the
gpg-agent SSH socket. That check can be slow. If you already know the answer,
state it with the `ssh-support` style and the plugin skips the check. Set it in
your `.zshrc`, before Oh My Zsh is sourced.

If you don't use `gpg-agent` as your SSH agent:

```zsh
zstyle ':omz:plugins:gpg-agent' ssh-support no
```

The plugin then only sets `GPG_TTY`. It leaves `SSH_AUTH_SOCK` and
`SSH_AGENT_PID` alone, and it doesn't update the agent's tty before each
command, which only SSH support needs.

If you do use `gpg-agent` as your SSH agent:

```zsh
zstyle ':omz:plugins:gpg-agent' ssh-support yes
```

The plugin then sets `SSH_AUTH_SOCK` without checking `enable-ssh-support`.
On Unix, the OpenSSH agent protocol is always enabled, but gpg-agent only sets
`SSH_AUTH_SOCK` itself when `enable-ssh-support` is configured in your
`gpg-agent.conf`. This setting only controls the plugin and does not change
`gpg-agent.conf`.

Leave the style unset to keep the automatic check.

## SSH integration

When integration is active, the plugin sets `SSH_AUTH_SOCK` from `gpgconf`
and clears `SSH_AGENT_PID` when a valid socket path is available. If `gpgconf`
is missing or a lookup fails, `SSH_AUTH_SOCK` is left unchanged. If
`gnupg_SSH_AUTH_SOCK_by` is set to a non-zero numeric value, gpg-agent already
set `SSH_AUTH_SOCK`, so the plugin clears `SSH_AGENT_PID` even when the lookup
fails; without that marker, a failed lookup leaves `SSH_AGENT_PID` unchanged.

The plugin also registers a `preexec` hook that runs
`gpg-connect-agent updatestartuptty /bye` before each interactive command
line when `gpg-connect-agent` is available. The SSH agent protocol does not
convey the terminal, so this
[directs passphrase prompts to the current terminal](https://www.gnupg.org/documentation/manuals/gnupg/Agent-UPDATESTARTUPTTY.html)
when several shells share one agent. The hook does not depend on a successful
socket lookup. If `gpg-connect-agent` is missing, the hook is not registered
or is removed.

Reloading the plugin with integration disabled removes its previous hook
without restoring earlier SSH variable values.
