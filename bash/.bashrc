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

