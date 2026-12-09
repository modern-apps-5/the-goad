# The music store's users service on the VM music-users
# (gitops/music-store/users-vm.yaml): a Python standard library HTTP
# server on port 5003, run by systemd. The VM's cloud-init only installs
# the Salt minion; the minion applies this state at every start.
#
# A change here reaches the running VM at its next highstate: the next
# minion start, or a job from the Salt UI. The service restarts when its
# code or unit changes.

music-users-code:
  file.managed:
    - name: /opt/music-users/users_http.py
    - source: salt://music-users/files/users_http.py
    - makedirs: True
    - mode: '0755'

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
      - file: music-users-code
      - file: music-users-unit
