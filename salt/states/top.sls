# Which states each minion gets, by the grain role that the minion's
# cloud-init sets. gitfs serves this directory from main (decision 58).
base:
  'role:music-users':
    - match: grain
    - music-users
