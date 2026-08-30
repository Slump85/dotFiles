
set -U fish_greeting

function update
  ~/bin/update.sh
end

# Claude Code
alias cc='claude --dangerously-skip-permissions'

# overwrite greeting
# potentially disabling fastfetch
#function fish_greeting
#    # smth smth
#end


# pnpm
set -gx PNPM_HOME "/home/slump/.local/share/pnpm"
if not string match -q -- $PNPM_HOME $PATH
  set -gx PATH "$PNPM_HOME" $PATH
end
# pnpm end

# scripts perso (~/bin -> dotFiles/scripts/bin)
if not string match -q -- "$HOME/bin" $PATH
  set -gx PATH "$HOME/bin" $PATH
end
