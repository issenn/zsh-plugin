export GPG_TTY=${TTY}

# shellcheck disable=SC1072,SC1073
() {
  emulate -L zsh

  # zstyle -t returns 0 for yes, 1 for no and 2 for an unset style.
  local ssh_support=0
  # The ssh-support style says whether gpg-agent is used as the ssh agent.
  # Setting it saves asking gpgconf, which can be slow.
  zstyle -t ':omz:plugins:gpg-agent' ssh-support || ssh_support=${?}

  # Explicitly disabled: only remove a hook left by an earlier load.
  # Everything below is only needed for ssh support
  if (( ssh_support == 1 )); then
    # shellcheck disable=SC2154
    if (( ${+functions[_gpg-agent_update-tty_preexec]} && ${+preexec_functions} )) &&
       (( ${preexec_functions[(I)_gpg-agent_update-tty_preexec]} )); then
      autoload -Uz add-zsh-hook
      add-zsh-hook -d preexec _gpg-agent_update-tty_preexec
      unfunction _gpg-agent_update-tty_preexec
    fi
    return 0
  fi

  local have_gpgconf=0
  if [[ ${gnupg_SSH_AUTH_SOCK_by:-0} != "${$}" ]]; then
    (( ${+commands[gpgconf]} )) && have_gpgconf=1
  fi

  local active=0
  local gpg_socket=''
  if (( ssh_support == 0 )); then
    active=1
  elif (( ssh_support == 2 )); then
    # An inherited gpg-agent socket or marker means SSH support is in use
    # even when enable-ssh-support is not set in gpg-agent.conf.
    if [[ ${gnupg_SSH_AUTH_SOCK_by:-} == <-> && ${gnupg_SSH_AUTH_SOCK_by} != 0 ]]; then
      active=1
    elif (( have_gpgconf )); then
      local -a agent_options fields
      # shellcheck disable=SC2034,SC2296
      agent_options=("${(@f)$(command gpgconf --list-options gpg-agent 2>/dev/null)}")
      # gpgconf puts the current value in field 10, counting empty fields.
      # shellcheck disable=SC2296
      fields=("${(@s.:.)agent_options[(r)enable-ssh-support:*]}")
      if [[ ${fields[10]:-} == 1 ]]; then
        active=1
      elif [[ -n ${SSH_AUTH_SOCK:-} ]]; then
        gpg_socket=$(command gpgconf --list-dirs agent-ssh-socket 2>/dev/null) || gpg_socket=''
        [[ ${gpg_socket} == /* && ${gpg_socket} != *$'\n'* && ${gpg_socket} == "${SSH_AUTH_SOCK}" ]] && active=1
      fi
    fi
  fi

  if (( active )); then
    local socket_set=0
    if [[ ${gnupg_SSH_AUTH_SOCK_by:-0} == "${$}" ]]; then
      # gpg-agent already set SSH_AUTH_SOCK for this shell.
      socket_set=1
    elif (( have_gpgconf )); then
      local socket
      if [[ -n ${gpg_socket} ]]; then
        socket=${gpg_socket}
      else
        socket=$(command gpgconf --list-dirs agent-ssh-socket 2>/dev/null) || socket=''
      fi
      # The socket may not exist until the agent starts, but its path must be usable.
      if [[ ${socket} == /* && ${socket} != *$'\n'* ]]; then
        export SSH_AUTH_SOCK="${socket}"
        socket_set=1
      fi
    fi
    if (( socket_set )) || [[ ${gnupg_SSH_AUTH_SOCK_by:-} == <-> && ${gnupg_SSH_AUTH_SOCK_by} != 0 ]]; then
      unset SSH_AGENT_PID
    fi
  fi

  if (( active )) && (( ${+commands[gpg-connect-agent]} )); then
    # The SSH agent protocol cannot tell pinentry which terminal to use.
    # Fix for passphrase prompt on the correct tty
    # See https://www.gnupg.org/documentation/manuals/gnupg/Agent-Options.html#option-_002d_002denable_002dssh_002dsupport
    function _gpg-agent_update-tty_preexec {
      # shellcheck disable=SC2317
      command gpg-connect-agent updatestartuptty /bye &>/dev/null || return 0
    }
    autoload -Uz add-zsh-hook
    add-zsh-hook preexec _gpg-agent_update-tty_preexec
  elif (( ${+functions[_gpg-agent_update-tty_preexec]} && ${+preexec_functions} )) &&
       (( ${preexec_functions[(I)_gpg-agent_update-tty_preexec]} )); then
    autoload -Uz add-zsh-hook
    add-zsh-hook -d preexec _gpg-agent_update-tty_preexec
    unfunction _gpg-agent_update-tty_preexec
  fi
}
