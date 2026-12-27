# shellcheck shell=bash
# Sourced before each shell command of a Claude Code session, by bash or zsh.
# Sets DISPLAY to the session's own screen once it has one.
# Ported from agent-shell.sh in https://github.com/pingdotgg/t3os (MIT, see LICENSE).
_screen_key=${CLAUDE_CODE_SESSION_ID:-}
if [[ $_screen_key =~ ^[a-zA-Z0-9-]{1,64}$ ]]; then
  # An agent started by another agent inherits that one's screen.
  if [[ -n ${AGENT_SCREEN:-} && ${DISPLAY:-} == "${AGENT_SCREEN#* }" && ${AGENT_SCREEN% *} != "$_screen_key" ]]; then
    unset DISPLAY
  fi
  if [[ -z ${DISPLAY:-} && -r /run/agent-screens/by-key/$_screen_key ]] &&
    read -r _screen_display <"/run/agent-screens/by-key/$_screen_key" &&
    [[ ${AGENT_SCREEN:-} != "$_screen_key $_screen_display" ]] && # removed on purpose, such as env -u DISPLAY
    [[ -S /tmp/.X11-unix/X${_screen_display#:} ]]; then
    export DISPLAY="$_screen_display" AGENT_SCREEN="$_screen_key $_screen_display"
  fi
fi
unset _screen_key _screen_display
