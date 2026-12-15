# if there is a virtualenv already loaded pyenv should not be loaded
# see https://github.com/ohmyzsh/ohmyzsh/issues/12589
[[ -n ${VIRTUAL_ENV:-} ]] && return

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

# This plugin loads pyenv into the current shell.
# Also loads pyenv-virtualenv if available.

# Look for pyenv in ${PATH} and verify that it's not a part of pyenv-win in WSL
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
  pyenvdirs=("${HOME}/.pyenv" "/usr/local/pyenv" "/opt/pyenv" "/usr/local/opt/pyenv")
  for dir in "${pyenvdirs[@]}"; do
    if [[ -d "${dir}/bin" ]]; then
      FOUND_PYENV=1
      break
    fi
  done

  if [[ ${FOUND_PYENV} -ne 1 ]]; then
    if (( ${+commands[brew]} )) && dir=$(brew --prefix pyenv 2>/dev/null); then
      if [[ -d "${dir}/bin" ]]; then
        FOUND_PYENV=1
      fi
    fi
  fi

  # If we found pyenv, load it but show a caveat about non-interactive shells
  if [[ ${FOUND_PYENV} -eq 1 ]]; then
    # Keep a custom PYENV_ROOT; pyenv itself lives in ${dir}
    export PYENV_ROOT="${PYENV_ROOT:=${dir}}"
    # Prepend via ${path} so an existing entry is moved instead of duplicated
    path=("${dir}/bin" "${path[@]:#${dir}/bin}")
    # Lets the shims warning below be skipped: ${PATH} was just fixed up here
    FOUND_PYENV_FALLBACK=1

    # Show warning due to bad pyenv configuration
    pyenv_config_warning "pyenv command not found in \${PATH}"
  fi
fi

if [[ ${FOUND_PYENV} -eq 1 ]]; then
  if [[ -z "${PYENV_ROOT}" ]]; then
    # This is only for backwards compatibility with users that previously relied
    # on this plugin exporting it. pyenv itself does not require it to be exported
    PYENV_ROOT="$(pyenv root)"
    export PYENV_ROOT
  fi

  # Warn only; `pyenv init -` below adds the shims. Skipping `pyenv init --path`
  # avoids its built-in `pyenv rehash` on every startup.
  # shellcheck disable=SC2299  # nested expansions are valid in zsh
  if [[ -z "${FOUND_PYENV_FALLBACK}" && -z "${path[(Re)${${PYENV_ROOT:-${HOME}/.pyenv}%/}/shims]}" ]]; then
    pyenv_config_warning "missing pyenv shims in \${PATH}"
  fi

  # Load pyenv
  eval "$(pyenv init - --no-rehash zsh)"

  # If pyenv-virtualenv exists, load it, probing the dispatcher's search
  # locations instead of forking `pyenv commands`.
  if [[ "${ZSH_PYENV_VIRTUALENV}" != false ]]; then
    # shellcheck disable=SC2206,SC1036,SC2168  # zsh syntax
    local -a _pyenv_vh_init=(
      ${commands[pyenv-virtualenv-init]:-}
      ${PYENV_ROOT:-${HOME}/.pyenv}/plugins/*/bin/pyenv-virtualenv-init(N)
      ${commands[pyenv]:A:h:h}/plugins/*/bin/pyenv-virtualenv-init(N)
    )
    if (( ${#_pyenv_vh_init} )); then
      eval "$("${_pyenv_vh_init[1]}" - zsh)"
    fi
    unset _pyenv_vh_init
  fi
fi

unset FOUND_PYENV FOUND_PYENV_FALLBACK pyenvdirs dir
unfunction pyenv_config_warning
