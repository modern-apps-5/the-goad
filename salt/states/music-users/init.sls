# The music store's users service on the VM music-users
# (gitops/music-store/users-vm.yaml): a Python standard library HTTP
# server on port 5003, run by systemd. The VM's cloud-init only installs
# the Salt minion; the minion applies this state at start and every 5
# minutes.
#
# The code is not here. The developer writes it in apps/music-store/users,
# and the workflow music-users-release.yml publishes it as a release.
# release.yaml names the release to run. Each release extracts to its own
# directory, /opt/music-users/current points to the one in release.yaml,
# and the service restarts when the link or the unit changes.
{% import_yaml 'music-users/release.yaml' as release %}

{% if release.version %}
{% set dir = '/opt/music-users/releases/' ~ release.version %}

music-users-code:
  archive.extracted:
    - name: {{ dir }}
    - source: {{ release.source }}
    - source_hash: sha256={{ release.sha256 }}
    - enforce_toplevel: False

music-users-current:
  file.symlink:
    - name: /opt/music-users/current
    - target: {{ dir }}
    - force: True
    # Swap the link with a rename, so it never points nowhere.
    - atomic: True
    - require:
      - archive: music-users-code

music-users-data:
  file.directory:
    - name: /var/lib/music-users

music-users-unit:
  file.managed:
    - name: /etc/systemd/system/music-users.service
    - source: salt://music-users/files/music-users.service
    - mode: '0644'

music-users:
  service.running:
    - enable: True
    - require:
      - file: music-users-data
    - watch:
      - file: music-users-current
      - file: music-users-unit

{% else %}

music-users-no-release:
  test.show_notification:
    - text: No users service release yet. salt/states/music-users/release.yaml has no version.

{% endif %}
