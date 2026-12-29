#!/usr/bin/env bash
# ValidateAvatars.sh - reports avatar logins whose files are missing and deletes files that are known not to be images.
# Without file(1) the type cannot be checked, so existing files are kept; an unknown type is never treated as proof of corruption.
have_file_command=1
command -v file >/dev/null 2>&1 || have_file_command=0
for avatar_path in "$@"; do
    avatar_login=${avatar_path##*/}
    avatar_login=${avatar_login%.png}
    if [ ! -f "$avatar_path" ]; then
        printf "%s\n" "$avatar_login"
    elif [ "$have_file_command" -eq 1 ]; then
        avatar_mime=$(file -b --mime-type -- "$avatar_path" 2>/dev/null) || avatar_mime=""
        case "$avatar_mime" in
            "" | image/*) ;;
            *)
                rm -f -- "$avatar_path"
                printf "%s\n" "$avatar_login"
                ;;
        esac
    fi
done
