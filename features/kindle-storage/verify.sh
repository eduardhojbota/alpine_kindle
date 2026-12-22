#!/bin/sh
set -eu
su alpine -c 'test -r /home/alpine/kindle && test -w /home/alpine/kindle'
