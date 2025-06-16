#
# ~/.bashrc
#

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

reset_color="\e[0m"
red="\e[31m"
yellow="\e[33m"
green="\e[32m"
blue="\e[34m"
magenta="\e[35m"
gray="\e[90m"

alias ls='ls --color=auto'
alias grep='grep --color=auto'
export PS1="${gray}[\t]${red}[${yellow}\u${green}@${blue}\h : ${magenta}\W${red}]${reset_color}\n\$ "

# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
__conda_setup="$('/home/slump/anaconda3/bin/conda' 'shell.bash' 'hook' 2> /dev/null)"
if [ $? -eq 0 ]; then
    eval "$__conda_setup"
else
    if [ -f "/home/slump/anaconda3/etc/profile.d/conda.sh" ]; then
        . "/home/slump/anaconda3/etc/profile.d/conda.sh"
    else
        export PATH="/home/slump/anaconda3/bin:$PATH"
    fi
fi
unset __conda_setup
# <<< conda initialize <<<

