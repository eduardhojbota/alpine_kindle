#!/bin/sh
set -eu
revision=bb44b051feeffe65659ff0a253f91a22e55d2fe6
su alpine -c "
    set -e
    cd /home/alpine
    git init -b master
    git remote add origin https://github.com/schuhumi/alpine_kindle_dotfiles
    git fetch origin $revision:refs/remotes/origin/master
    git reset --hard $revision
    git update-ref ORIG_HEAD $revision
"
