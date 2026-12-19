set -g fish_color_normal cdd6f4
set -g fish_color_command 89b4fa
set -g fish_color_param f2cdcd
set -g fish_color_keyword cba6f7
set -g fish_color_quote a6e3a1
set -g fish_color_redirection f5c2e7
set -g fish_color_end fab387
set -g fish_color_error f38ba8
set -g fish_color_comment 7f849c
set -g fish_color_operator f5c2e7
set -g fish_color_autosuggestion 6c7086
set -g fish_color_selection --background=313244
set -g fish_color_search_match --background=313244

function fish_prompt
    set -l last $status
    set -l arrow b4befe
    test $last -ne 0; and set arrow f38ba8
    set_color -o 94e2d5; echo -n (prompt_pwd)
    set_color normal; set_color cba6f7; echo -n (fish_git_prompt ' %s')
    echo
    set_color -o $arrow; echo -n '❯ '
    set_color normal
end
