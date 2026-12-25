# This plugin loads rbw into the current shell.
# Also writes its configuration from RBW_* variables if no config exists yet.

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
    # Write the configuration from RBW_* variables when no config file exists
    # yet. Checking for the file avoids forking `rbw config show` at startup.
    # The path follows the `directories` crate rbw resolves its directories
    # with: macOS ignores XDG, and elsewhere XDG_CONFIG_HOME must be absolute.
    # rbw 1.5+ uses "rbw-<profile>" when RBW_PROFILE is set, transformed the
    # way the crate transforms the application name.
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
  fi
}
