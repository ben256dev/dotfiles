# ~/.bashrc: executed by bash(1) for non-login shells.

# Prepend a directory to PATH if it exists and isn't already there, so nested
# shells (tmux, subshells) don't pile up duplicates.
path_prepend() {
    if [ -d "$1" ] && [[ ":$PATH:" != *":$1:"* ]]; then
        PATH="$1:$PATH"
    fi
}

# User-installed tools (v, uv tools, ...), needed in non-interactive shells too.
path_prepend "$HOME/.local/bin"

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# Keep terminal colors enabled even when a parent process exports NO_COLOR.
unset NO_COLOR

# History: skip duplicates and lines starting with a space; append, don't overwrite.
HISTCONTROL=ignoreboth
shopt -s histappend
HISTSIZE=50000
HISTFILESIZE=100000

shopt -s checkwinsize  # keep LINES/COLUMNS updated after each command
shopt -s globstar      # ** matches across directories

# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(cat /etc/debian_chroot)
fi

if [ -x /usr/bin/tput ] && tput setaf 1 >&/dev/null; then
    PS1='${debian_chroot:+($debian_chroot)}\[\033[01;92m\]\u@\h\[\033[00m\]:\[\033[01;94m\]\w\[\033[00m\]\$ '
else
    PS1='${debian_chroot:+($debian_chroot)}\u@\h:\w\$ '
fi

# If this is an xterm set the title to user@host:dir
case "$TERM" in
xterm*|rxvt*)
    PS1="\[\e]0;${debian_chroot:+($debian_chroot)}\u@\h: \w\a\]$PS1"
    ;;
esac

# Colored ls/grep. Default colors, but bright blue directories and bright
# green executables.
if [ -x /usr/bin/dircolors ]; then
    eval "$(dircolors -b)"
    LS_COLORS="${LS_COLORS%:}:di=01;94:ex=01;92"
    alias ls='ls --color=auto'
    alias grep='grep --color=auto'
    alias fgrep='fgrep --color=auto'
    alias egrep='egrep --color=auto'
fi

alias ll='ls -alF'
alias la='ls -A'
alias l='ls -CF'

# Add an "alert" alias for long running commands.  Use like so:
#   sleep 10; alert
alias alert='notify-send --urgency=low -i "$([ $? = 0 ] && echo terminal || echo error)" "$(history|tail -n1|sed -e '\''s/^\s*[0-9]\+\s*//;s/[;&|]\s*alert$//'\'')"'

if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi

# enable programmable completion features
if ! shopt -oq posix; then
  if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
  elif [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
  fi
fi

# Machine-specific aliases that don't belong in the repo
if [ -f ~/.local_aliases ]; then
    . ~/.local_aliases
fi

path_prepend "$HOME/bin"
path_prepend "$HOME/.bin"

path_prepend "$HOME/.cargo/bin"

# annoying ass firefox warnings
alias firefox='G_MESSAGES_DEBUG=crit firefox 2>/dev/null'

# vc: fc in nvim. vc edits the last command; vc ! edits what you pick from
# the terminal with tmux's copy mode (v --pinned). Either way :wq runs what
# you saved in this shell, and :q (without :w) or :cq runs nothing.
# __vc_edit FILE [!]: true if there is something to run, written to FILE.
__vc_edit() {
    if [ "${2:-}" = '!' ]; then
        V_PIN_OUT=$1 command v --pinned && [ -s "$1" ]
        return
    fi
    # The last command that isn't vc itself. fc -ln puts a tab and a space
    # before it.
    local n cmd
    for ((n = 1; ; n++)); do
        cmd=$(fc -ln "-$n" "-$n" 2>/dev/null) || return 1
        cmd=${cmd#$'\t'} cmd=${cmd# }
        [[ $cmd =~ ^[[:space:]]*vc([[:space:]]|$) ]] || break
    done
    printf '%s\n' "$cmd" > "$1"
    # Dated 1970 until :w writes it.
    touch -d @0 -- "$1"
    [ -z "${V_NEWLINE:-}" ] || printf '\n'
    command nvim -c 'set filetype=bash' -- "$1" || return
    [ "$(stat -c %Y -- "$1")" != 0 ] && [ -s "$1" ]
}
# (Shells from before vc was a function have it as an alias, which would
# turn this definition into a syntax error when .bashrc is sourced again.)
unalias vc 2>/dev/null
vc() {
    if [ "$#" -gt 1 ] || { [ "$#" = 1 ] && [ "$1" != '!' ]; }; then
        printf 'usage: vc [!]\n' >&2
        return 2
    fi
    local out cmds=
    out=$(mktemp) || return
    if __vc_edit "$out" "$@"; then
        IFS= read -rd '' cmds < "$out"
        cmds=${cmds%$'\n'}
    fi
    rm -f -- "$out"
    [ -n "$cmds" ] || return 0
    printf '%s\n' "$cmds"
    history -s -- "$cmds"
    eval "$cmds"
}

path_prepend "$HOME/flutter/bin"

# fnm (Node version manager)
FNM_PATH="$HOME/.local/share/fnm"
if [ -d "$FNM_PATH" ]; then
    path_prepend "$FNM_PATH"
    eval "$(fnm env)"
fi

# fzf
if [ -f /usr/share/doc/fzf/examples/key-bindings.bash.gz ]; then
    source <(zcat /usr/share/doc/fzf/examples/key-bindings.bash.gz)
elif [ -f /usr/share/doc/fzf/examples/key-bindings.bash ]; then
    source /usr/share/doc/fzf/examples/key-bindings.bash
fi

if [ -f /usr/share/doc/fzf/examples/completion.bash.gz ]; then
    source <(zcat /usr/share/doc/fzf/examples/completion.bash.gz)
elif [ -f /usr/share/doc/fzf/examples/completion.bash ]; then
    source /usr/share/doc/fzf/examples/completion.bash
elif [ -f /usr/share/bash-completion/completions/fzf ]; then
    source /usr/share/bash-completion/completions/fzf
fi

# No nvim at the prompt, as there's no vim: use v, which opens files in it
# (and won't open .env files). Scripts, v itself and git (core.editor) still
# run nvim, and so does command nvim.
nvim() {
    printf 'nvim: use v (or command nvim)\n' >&2
    return 127
}

# v ! pins terminal lines, and v !- (v ! -) or v !42 should work too, but
# bash reads !- as history: an error, or !-3 quietly becomes the command
# three back. So Enter, on v's lines, first turns history expansion off
# (set +H), and the next prompt turns it back on. The line stays as typed.
#
# v ! lines (a ! among v's first words: v !-, v ~!, v -12 !; or v -v,
# v --pinned; vc, vc !), in
# tmux, Enter runs itself, without readline's newline:
# copy mode opens with the screen as it was, and v puts the newline in
# after the lines are picked (V_NEWLINE). Enter is a macro, this function
# then \C-x\C-^, which it binds to accept-line, or for those lines to a
# no-op, the line already run.
if [[ $- == *i* ]]; then
    __v_enter() {
        bind '"\C-x\C-^": accept-line'
        [[ $READLINE_LINE =~ ^[[:space:]]*(v[[:space:]]|vc([[:space:]]|$)) ]] || return 0
        # Drop the matched source text before Bash parses its shell syntax.
        local grep_row=$'^[ \t]*v[ \t]+([^:\n]+):([0-9]+):[^\n]*$'
        if [[ $READLINE_LINE =~ $grep_row && -f ${BASH_REMATCH[1]} ]]; then
            printf -v READLINE_LINE 'v %s . %q' "${BASH_REMATCH[2]}" "${BASH_REMATCH[1]}"
            READLINE_POINT=${#READLINE_LINE}
        fi
        if [ -n "${TMUX:-}" ] &&
            [[ $READLINE_LINE =~ ^[[:space:]]*vc([[:space:]]+!)?[[:space:]]*$ ||
               $READLINE_LINE =~ ^[[:space:]]*v([[:space:]]+[-~0-9]+)*[[:space:]]+([-~0-9]*!|-v([[:space:]]|$)|--visual([[:space:]]|$)|-p([[:space:]]|$)|--pinned([[:space:]]|$)) ]]; then
            local line=$READLINE_LINE prompt=${PS1@P}
            history -s -- "$line"
            READLINE_LINE='' READLINE_POINT=0
            # Bash wipes the line before running this: put it back, without
            # PS1's \[ \] markers (\001 \002 once expanded).
            prompt=${prompt//$'\001'/}
            printf '%s%s' "${prompt//$'\002'/}" "$line"
            if [[ $line =~ ^[[:space:]]*vc([[:space:]]+(!))?[[:space:]]*$ ]]; then
                # vc: what :wq saved goes on the command line, and the rest
                # of Enter (accept-line) runs it, as if typed.
                # (read, not $(<"$out"): after that, bash 5.2 runs a
                # line of several commands wrong: cd / as / alone.)
                local out cmds
                out=$(mktemp) || return 0
                if V_NEWLINE=1 __vc_edit "$out" ${BASH_REMATCH[2]}; then
                    IFS= read -rd '' cmds < "$out"
                    READLINE_LINE=${cmds%$'\n'} READLINE_POINT=${#READLINE_LINE}
                    rm -f -- "$out"
                    return 0
                fi
                rm -f -- "$out"
            else
                (export V_NEWLINE=1; eval "$line")
            fi
            bind '"\C-x\C-^": redraw-current-line'
            return 0
        fi
        set +H
        __v_history_was_off=1
    }
    __v_history_on() {
        [ -z "${__v_history_was_off:-}" ] || set -H
        unset __v_history_was_off
    }
    PROMPT_COMMAND+=(__v_history_on)
    bind -x '"\C-x\C-]": __v_enter'
    bind '"\C-x\C-^": accept-line'
    bind '"\C-m": "\C-x\C-]\C-x\C-^"'
fi

export EDITOR=v VISUAL=v

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
