# This plugin loads rbw into the current shell.
# Also writes its configuration from RBW_* variables if no config exists yet,
# generates zsh completions, and defines rbwpw to copy passwords to the clipboard.

# shellcheck disable=SC1072,SC1073
() {
  emulate -L zsh

  # Keep ${path} unique across reloads; -g because oh-my-zsh sources plugins
  # inside a function, where `typeset -U path` would be local and empty
  typeset -gU path

  # Directory rbw was found in when not on PATH
  local _rbw_dir=

  # Look for rbw in ${PATH}
  local FOUND_RBW
  # shellcheck disable=SC2154
  if (( ! ${+commands[rbw]} )); then
    FOUND_RBW=0
  else
    FOUND_RBW=1
  fi

  # Look for rbw in standard locations, then Homebrew
  if [[ ${FOUND_RBW} -ne 1 ]]; then
    local -a _rbw_dirs
    _rbw_dirs=("${HOME}/.rbw" "/usr/local/rbw" "/opt/rbw")
    for _rbw_dir in "${_rbw_dirs[@]}"; do
      if [[ -n ${_rbw_dir} && -d "${_rbw_dir}/bin" ]]; then
        FOUND_RBW=1
        break
      fi
    done

    if [[ ${FOUND_RBW} -ne 1 ]]; then
      _rbw_dir=
      if (( ${+commands[brew]} )); then
        _rbw_dir=$(command brew --prefix rbw 2>/dev/null)
      fi
      [[ -n ${_rbw_dir} ]] || _rbw_dir=/usr/local/opt/rbw
      if [[ -d "${_rbw_dir}/bin" ]]; then
        FOUND_RBW=1
      fi
    fi

    # If we found rbw, load it
    if [[ ${FOUND_RBW} -eq 1 ]]; then
      # Prepend via ${path} so an existing entry is moved instead of duplicated
      path=("${_rbw_dir}/bin" "${path[@]:#${_rbw_dir}/bin}")
    fi
  fi

  if [[ ${FOUND_RBW} -eq 1 ]]; then
    # Cache directory for generated completions; ZSH_CACHE_DIR is set by
    # oh-my-zsh and zinit, not by a bare zsh.
    local _rbw_cache="${ZSH_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/zsh}"
    local _rbw_completions="${_rbw_cache}/completions"
    [[ -d "${_rbw_completions}" ]] || command mkdir -p "${_rbw_completions}"

    # Let the completion system find the generated file
    fpath=("${_rbw_completions}" "${fpath[@]:#${_rbw_completions}}")

    # If the completion file is missing or empty, we need to autoload it and
    # bind it to `rbw`. Otherwise, compinit will have already done that.
    if [[ ! -s "${_rbw_completions}/_rbw" ]]; then
      typeset -g -A _comps
      autoload -Uz _rbw
      _comps[rbw]=_rbw
    elif (( ${+functions[compdef]} )) && [[ -z "${_comps[rbw]:-}" ]]; then
      # compinit may have run before this plugin added the directory to fpath
      compdef _rbw rbw
    fi

    # Regenerate when the cache is missing, empty, or older than the binary.
    # Keep the temp file hidden from fpath, move it into place atomically, and
    # leave the cache untouched when rbw fails so the next shell retries.
    # shellcheck disable=SC2154
    if [[ ! -s "${_rbw_completions}/_rbw" || "${commands[rbw]}" -nt "${_rbw_completions}/_rbw" ]]; then
      zmodload -F zsh/files b:zf_mv
      () {
        local out
        out=$(command rbw gen-completions zsh) || return
        [[ -n "${out}" ]] || return
        local TMPPREFIX="${_rbw_completions}/._rbw"
        zf_mv -f -- =( print -r -- "${out}" ) "${_rbw_completions}/_rbw"
      } &|
    fi

    # Write the configuration from RBW_* variables when no config file exists
    # yet. Checking for the file avoids forking `rbw config show` at startup.
    # The path matches how rbw resolves its directories through the
    # `directories` crate: macOS ignores XDG, and elsewhere XDG_CONFIG_HOME
    # must be absolute. rbw 1.5+ uses "rbw-<profile>" when RBW_PROFILE is set,
    # transformed the way the crate transforms the application name.
    local _rbw_profile="rbw"
    [[ -n "${RBW_PROFILE}" ]] && _rbw_profile="rbw-${RBW_PROFILE}"
    local _rbw_config
    if [[ "${OSTYPE}" == darwin* ]]; then
      # spaces become "-" in the application name
      _rbw_config="${HOME}/Library/Application Support/${_rbw_profile// /-}/config.json"
    else
      local _rbw_config_home="${HOME}/.config"
      [[ "${XDG_CONFIG_HOME}" == /* ]] && _rbw_config_home="${XDG_CONFIG_HOME}"
      # the application name is lowercased and whitespace is stripped
      # shellcheck disable=SC2296  # nested expansions are valid in zsh
      _rbw_config="${_rbw_config_home}/${${(L)_rbw_profile}//[[:space:]]/}/config.json"
    fi

    # Only configure when an RBW_* variable is set. Ask rbw itself when the
    # expected config file is missing, in case the installed rbw resolves its
    # directory differently than the path above.
    if [[ -n "${RBW_EMAIL}${RBW_BASE_URL}${RBW_IDENTITY_URL}${RBW_LOCK_TIMEOUT}${RBW_PINENTRY}" ]] &&
       [[ ! -e "${_rbw_config}" ]] &&
       ! command rbw config show &>/dev/null; then
      if [[ -n "${RBW_EMAIL}" ]]; then
        command rbw config set email "${RBW_EMAIL}"
      fi
      if [[ -n "${RBW_BASE_URL}" ]]; then
        command rbw config set base_url "${RBW_BASE_URL}"
      fi
      if [[ -n "${RBW_IDENTITY_URL}" ]]; then
        command rbw config set identity_url "${RBW_IDENTITY_URL}"
      fi
      if [[ -n "${RBW_LOCK_TIMEOUT}" ]]; then
        command rbw config set lock_timeout "${RBW_LOCK_TIMEOUT}"
      fi
      if [[ -n "${RBW_PINENTRY}" ]]; then
        command rbw config set pinentry "${RBW_PINENTRY}"
      fi
    fi

    # Select the clipboard backend for this system and return its name in
    # REPLY, preferring an existing clipcopy (from oh-my-zsh's clipboard
    # library) and falling back to platform tools
    _rbw_clipdetect() {
      emulate -L zsh
      # shellcheck disable=SC2154
      if (( ${+functions[clipcopy]} )); then
        REPLY=clipcopy
      elif (( ${+commands[pbcopy]} )); then
        REPLY=pbcopy
      elif [[ -n "${WAYLAND_DISPLAY}" ]] && (( ${+commands[wl-copy]} )); then
        REPLY=wl-copy
      elif [[ -n "${DISPLAY}" ]] && (( ${+commands[xclip]} )); then
        REPLY=xclip
      elif [[ -n "${DISPLAY}" ]] && (( ${+commands[xsel]} )); then
        REPLY=xsel
      else
        REPLY=
        return 1
      fi
    }

    # Copy stdin to the clipboard
    _rbw_clipcopy() {
      emulate -L zsh
      _rbw_clipdetect || { print -u2 -- "rbwpw: no clipboard tool found"; return 1; }
      case "${REPLY}" in
        clipcopy) clipcopy ;;
        pbcopy) command pbcopy ;;
        wl-copy) command wl-copy ;;
        xclip) command xclip -selection clipboard ;;
        xsel) command xsel --clipboard --input ;;
      esac
    }

    # Clear the clipboard using the same backend; wl-copy and xsel have
    # dedicated clear flags
    _rbw_clipclear() {
      emulate -L zsh
      _rbw_clipdetect || return 1
      case "${REPLY}" in
        clipcopy) clipcopy </dev/null ;;
        pbcopy) command pbcopy </dev/null ;;
        wl-copy) command wl-copy --clear ;;
        xclip) command xclip -selection clipboard </dev/null ;;
        xsel) command xsel --clipboard --clear ;;
      esac
    }

    # Copy the password of a service to the clipboard and clear it after 20
    # seconds, unless another rbwpw call has replaced it in the meantime
    rbwpw() {
      emulate -L zsh
      if (( ${#} != 1 )); then
        print -u2 -- "usage: rbwpw <service>"
        return 1
      fi
      local service="${1}"
      if ! command rbw unlock; then
        print -u2 -- "rbw is locked"
        return 1
      fi
      local pw
      pw=$(command rbw get -- "${service}" 2>/dev/null)
      if [[ -z "${pw}" ]]; then
        print -u2 -- "${service} not found"
        return 1
      fi

      # Identify this call; the cleanup below only clears the clipboard if a
      # later rbwpw call has not replaced the marker
      local cache="${ZSH_CACHE_DIR:-${XDG_CACHE_HOME:-${HOME}/.cache}/zsh}"
      local marker="${cache}/.rbwpw"
      local random="${RANDOM}"
      command mkdir -p "${cache}"
      print -r -- "${random}" >| "${marker}"

      if ! print -rn -- "${pw}" | _rbw_clipcopy; then
        return 1
      fi
      print -- "password for ${service} copied!"

      {
        sleep 20 &&
          [[ -f "${marker}" ]] &&
          [[ "$(<"${marker}")" == "${random}" ]] &&
          _rbw_clipclear 2>/dev/null &&
          command rm -f -- "${marker}" &>/dev/null
      } &|
    }

    # Complete service names for rbwpw from rbw ls
    _rbwpw() {
      emulate -L zsh
      local -a services
      services=("${(@f)$(command rbw ls 2>/dev/null)}")
      if [[ -n "${services[1]:-}" ]]; then
        compadd -a -- services
      fi
    }

    # compdef may not be defined yet if compinit runs after this plugin
    # shellcheck disable=SC2154
    if (( ${+functions[compdef]} )); then
      compdef _rbwpw rbwpw
    fi
  fi
}
