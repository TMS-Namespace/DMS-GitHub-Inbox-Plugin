#!/usr/bin/env bash
# ValidateAvatars.sh - reports avatar logins whose files are missing and deletes files that are not images.
for avatar_path in "$@"; do
    avatar_login=${avatar_path##*/}
    avatar_login=${avatar_login%.png}
    if [ ! -f "$avatar_path" ]; then
        printf "%s\n" "$avatar_login"
    else
        avatar_mime=$(file -b --mime-type -- "$avatar_path" 2>/dev/null) || avatar_mime=""
        case "$avatar_mime" in
            image/*) ;;
            *)
                rm -f -- "$avatar_path"
                printf "%s\n" "$avatar_login"
                ;;
        esac
    fi
done
