#!/bin/sh

# The eic-news output is printed for opt-in users who have
# the file .eic-news in their home directory.
if [ -f "$HOME/.eic-news" ]; then
  _eic_news_sourced=1
  . /opt/local/bin/eic-news
  unset _eic_news_sourced
fi
