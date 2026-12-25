# rbw plugin

This plugin looks for [rbw](https://github.com/doy/rbw), an unofficial
[Bitwarden](https://bitwarden.com) CLI, and loads it if it's found. It also
writes the rbw configuration from environment variables when no config file
exists yet.

To use it, add `rbw` to the plugins array in your zshrc file:

```zsh
plugins=(... rbw)
```

The plugin looks for `rbw` in `PATH`, then in `~/.rbw/bin`, `/usr/local/rbw/bin`
and `/opt/rbw/bin`, and finally in the directory reported by `brew --prefix rbw`
(or `/usr/local/opt/rbw` when `brew` is unavailable).

## Settings

When no rbw config file exists yet, the plugin runs `rbw config set` for each of
these environment variables that is set:

- `RBW_EMAIL`: sets `email`.
- `RBW_BASE_URL`: sets `base_url`.
- `RBW_IDENTITY_URL`: sets `identity_url`.
- `RBW_LOCK_TIMEOUT`: sets `lock_timeout`.
- `RBW_PINENTRY`: sets `pinentry`.

If none of these variables is set, the plugin does not write a configuration.
An existing rbw config file is never overwritten. After the configuration file
exists, change settings with `rbw config set` or by editing the config file
directly.

## Configuration file

The plugin checks for the config file in the same place rbw uses it:
`~/Library/Application Support/rbw/config.json` on macOS and
`$XDG_CONFIG_HOME/rbw/config.json` (or `~/.config/rbw/config.json` when
`XDG_CONFIG_HOME` is unset or not an absolute path) elsewhere. When
`RBW_PROFILE` is set, rbw 1.5 and later use a `rbw-<profile>` directory instead
of `rbw`.

If the file is missing at that path, the plugin runs `rbw config show` before
writing, so a configuration created by an rbw that resolves its directory
differently is not overwritten.
