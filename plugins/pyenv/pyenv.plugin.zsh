# if there is a virtualenv already loaded pyenv should not be loaded
# see https://github.com/ohmyzsh/ohmyzsh/issues/12589
[[ -n ${VIRTUAL_ENV:-} ]] && return

# This plugin loads pyenv into the current shell.
# Also loads pyenv-virtualenv if available.

# shellcheck disable=SC1072,SC1073
() {
  emulate -L zsh

  # Keep ${path} unique across reloads; -g because oh-my-zsh sources plugins
  # inside a function, where `typeset -U path` would be local and empty
  typeset -gU path

  pyenv_config_warning() {
    [[ "${ZSH_PYENV_QUIET}" != true ]] || return 0

    local reason="${1}"
    local pyenv_root="${PYENV_ROOT/#${HOME}/"\${HOME}"}"
    # shellcheck disable=SC2296
    cat >&2 <<EOF
Found pyenv, but it is badly configured (${reason}). pyenv might not
work correctly for non-interactive shells (for example, when run from a script).
${(%):-"%B%F{yellow}"}
To fix this message, add these lines to the '.profile' and '.zprofile' files
in your home directory:
${(%):-"%f"}
export PYENV_ROOT="${pyenv_root}"
export PATH="\${PYENV_ROOT}/bin:\${PATH}"
eval "\$(pyenv init --path)"
${(%):-"%F{yellow}"}
You'll need to restart your user session for the changes to take effect.${(%):-%b%f}
For more information go to https://github.com/pyenv/pyenv/#installation.
EOF
  }

  # Directory pyenv was found in when not on PATH
  local _pyenv_dir=
  local _pyenv_fallback=

  # Look for pyenv in ${PATH} and verify that it's not a part of pyenv-win in WSL
  local FOUND_PYENV
  # shellcheck disable=SC2154
  if (( ! ${+commands[pyenv]} )); then
    FOUND_PYENV=0
  elif [[ "${commands[pyenv]}" = */pyenv-win/* && "$(uname -r)" = *icrosoft* ]]; then
    FOUND_PYENV=0
  else
    FOUND_PYENV=1
  fi

  # Look for pyenv and try to load it (will only work on interactive shells)
  if [[ ${FOUND_PYENV} -ne 1 ]]; then
    # A set PYENV_ROOT goes first: its bin/ may not be on PATH yet
    local -a _pyenv_dirs
    _pyenv_dirs=(${PYENV_ROOT:+"${PYENV_ROOT}"} "${HOME}/.pyenv" "/usr/local/pyenv" "/opt/pyenv")
    for _pyenv_dir in "${_pyenv_dirs[@]}"; do
      if [[ -n ${_pyenv_dir} && -d "${_pyenv_dir}/bin" ]]; then
        FOUND_PYENV=1
        break
      fi
    done

    if [[ ${FOUND_PYENV} -ne 1 ]]; then
      _pyenv_dir=
      if (( ${+commands[brew]} )); then
        _pyenv_dir=$(command brew --prefix pyenv 2>/dev/null)
      fi
      [[ -n ${_pyenv_dir} ]] || _pyenv_dir=/usr/local/opt/pyenv
      if [[ -d "${_pyenv_dir}/bin" ]]; then
        FOUND_PYENV=1
      fi
    fi

    # If we found pyenv, load it
    if [[ ${FOUND_PYENV} -eq 1 ]]; then
      # Standard locations are PYENV_ROOT candidates. A Homebrew keg (marked by
      # .brew) only holds the binary: adopt it only when it is not a keg and
      # versions or shims are already there, or `pyenv init` would create them
      # inside the Cellar
      # shellcheck disable=SC2299  # nested expansions are valid in zsh
      if (( ${_pyenv_dirs[(Ie)${_pyenv_dir}]} )) || [[ ! -e "${_pyenv_dir}/.brew" && ( -d "${_pyenv_dir}/versions" || -d "${_pyenv_dir}/shims" ) ]]; then
        export PYENV_ROOT="${PYENV_ROOT:=${_pyenv_dir}}"
      fi
      # Prepend via ${path} so an existing entry is moved instead of duplicated
      path=("${_pyenv_dir}/bin" "${path[@]:#${_pyenv_dir}/bin}")
      # Lets the shims warning below be skipped: ${PATH} was just fixed up here
      _pyenv_fallback=1

      # Show warning due to bad pyenv configuration
      pyenv_config_warning "pyenv command not found in \${PATH}"
    fi
  fi

  if [[ ${FOUND_PYENV} -eq 1 ]]; then
    if [[ -z "${PYENV_ROOT}" ]]; then
      # pyenv does not infer its root from the binary's location: adopt the
      # directory around a pyenv on PATH when it is not a Homebrew keg and
      # holds versions or shims
      _pyenv_dir=${commands[pyenv]:-}
      [[ -n ${_pyenv_dir} ]] && _pyenv_dir=${_pyenv_dir:A:h:h}
      if [[ -n ${_pyenv_dir} && ! -e "${_pyenv_dir}/.brew" && ( -d "${_pyenv_dir}/versions" || -d "${_pyenv_dir}/shims" ) ]]; then
        export PYENV_ROOT="${_pyenv_dir}"
      else
        # Export for child processes; pyenv itself defaults to ~/.pyenv
        PYENV_ROOT="$(command pyenv root)"
        export PYENV_ROOT
      fi
    fi

    # Warn only; `pyenv init -` below adds the shims. Skipping `pyenv init --path`
    # avoids its built-in `pyenv rehash` on every startup.
    # shellcheck disable=SC2299  # nested expansions are valid in zsh
    if [[ -z "${_pyenv_fallback}" && -z "${path[(Re)${${PYENV_ROOT:-${HOME}/.pyenv}%/}/shims]}" ]]; then
      pyenv_config_warning "missing pyenv shims in \${PATH}"
    fi

    # Load pyenv
    eval "$(command pyenv init - --no-rehash zsh)"
    # pyenv init prepends shims with a scalar PATH assignment, bypassing -U
    path=("${path[@]}")

    # If pyenv-virtualenv exists, load it, probing the dispatcher's search
    # locations instead of forking `pyenv commands`.
    if [[ "${ZSH_PYENV_VIRTUALENV}" != false ]]; then
      # shellcheck disable=SC2206,SC1036  # zsh syntax
      local -a _pyenv_vh_init=(
        ${commands[pyenv-virtualenv-init]:-}
        ${PYENV_ROOT:-${HOME}/.pyenv}/plugins/*/bin/pyenv-virtualenv-init(N)
        ${commands[pyenv]:A:h:h}/plugins/*/bin/pyenv-virtualenv-init(N)
      )
      if (( ${#_pyenv_vh_init} )); then
        eval "$("${_pyenv_vh_init[1]}" - zsh)"
        # pyenv-virtualenv-init prepends shims with a scalar PATH assignment
        path=("${path[@]}")
      fi
    fi
  fi

  unfunction pyenv_config_warning
}
