# This plugin loads plenv into the current shell.

# shellcheck disable=SC1072,SC1073
() {
  emulate -L zsh

  # Keep ${path} unique across reloads; -g because oh-my-zsh sources plugins
  # inside a function, where `typeset -U path` would be local and empty
  typeset -gU path

  # Directory plenv was found in when not on PATH
  local _plenv_dir=

  # Look for plenv in ${PATH}
  local FOUND_PLENV
  # shellcheck disable=SC2154
  if (( ! ${+commands[plenv]} )); then
    FOUND_PLENV=0
  else
    FOUND_PLENV=1
  fi

  # Look for plenv and try to load it
  if [[ ${FOUND_PLENV} -ne 1 ]]; then
    # A set PLENV_ROOT goes first: its bin/ may not be on PATH yet
    local -a _plenv_dirs
    _plenv_dirs=(${PLENV_ROOT:+"${PLENV_ROOT}"} "${HOME}/.plenv" "/usr/local/plenv" "/opt/plenv")
    for _plenv_dir in "${_plenv_dirs[@]}"; do
      if [[ -n ${_plenv_dir} && -d "${_plenv_dir}/bin" ]]; then
        FOUND_PLENV=1
        break
      fi
    done

    if [[ ${FOUND_PLENV} -ne 1 ]]; then
      _plenv_dir=
      if (( ${+commands[brew]} )); then
        _plenv_dir=$(command brew --prefix plenv 2>/dev/null)
      fi
      [[ -n ${_plenv_dir} ]] || _plenv_dir=/usr/local/opt/plenv
      if [[ -d "${_plenv_dir}/bin" ]]; then
        FOUND_PLENV=1
      fi
    fi

    # If we found plenv, load it
    if [[ ${FOUND_PLENV} -eq 1 ]]; then
      # Standard locations are PLENV_ROOT candidates. A Homebrew keg (marked by
      # .brew) only holds the binary: adopt it only when it is not a keg and
      # versions or shims are already there, or `plenv init` would create them
      # inside the Cellar
      # shellcheck disable=SC2299  # nested expansions are valid in zsh
      if (( ${_plenv_dirs[(Ie)${_plenv_dir}]} )) || [[ ! -e "${_plenv_dir}/.brew" && ( -d "${_plenv_dir}/versions" || -d "${_plenv_dir}/shims" ) ]]; then
        export PLENV_ROOT="${PLENV_ROOT:=${_plenv_dir}}"
      fi
      # Prepend via ${path} so an existing entry is moved instead of duplicated
      path=("${_plenv_dir}/bin" "${path[@]:#${_plenv_dir}/bin}")
    fi
  fi

  if [[ ${FOUND_PLENV} -eq 1 ]]; then
    if [[ -z "${PLENV_ROOT}" ]]; then
      # plenv does not infer its root from the binary's location: adopt the
      # directory around a plenv on PATH when it is not a Homebrew keg and
      # holds versions or shims
      _plenv_dir=${commands[plenv]:-}
      [[ -n ${_plenv_dir} ]] && _plenv_dir=${_plenv_dir:A:h:h}
      if [[ -n ${_plenv_dir} && ! -e "${_plenv_dir}/.brew" && ( -d "${_plenv_dir}/versions" || -d "${_plenv_dir}/shims" ) ]]; then
        export PLENV_ROOT="${_plenv_dir}"
      else
        # Export for child processes; plenv itself defaults to ~/.plenv
        PLENV_ROOT="$(command plenv root)"
        export PLENV_ROOT
      fi
    fi

    # Load plenv
    eval "$(command plenv init - --no-rehash zsh)"
    # plenv init prepends shims with a scalar PATH assignment, bypassing -U
    path=("${path[@]}")
  fi
}
