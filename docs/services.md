# Services

Auto-generated mirror — do not edit by hand. Source of truth: `flake.services` in `vars/homelab.nix` (via `scripts/update-services-docs.sh`).

Zones (from `flake.domains`); Caddy aborts non-tailnet requests for `private` names, except the old Forgejo name, which redirects:

- `private`: `samtee.party`
- `professional`: `samtee.uk`
- `public`: `samt.ee`

|        Service        |  Machine  |  Port   |  Subdomain   |      Zone      |
| :-------------------: | :-------: | :-----: | :----------: | :------------: |
|     alertmanager      |   duet    |  9093   |    alerts    |    private     |
|         anki          |  oracle   |  27701  |     anki     |    private     |
|        atticd         |  oracle   |  27702  |    cache     |     public     |
|         atuin         |  oracle   |  8888   |    atuin     |    private     |
|    audiobookshelf     |     -     |  8000   |    audio     |    private     |
|        backup         |   duet    |    -    |      -       |    private     |
|        bazarr         |   u410    |  6767   |    bazarr    |    private     |
|         caddy         |  oracle   |    -    |      -       |    private     |
|      calibre-web      |  oracle   |  8083   |    books     |     public     |
|  cliproxy-usage-ntfy  |   u410    |    -    |      -       |    private     |
|      cliproxyapi      |   u410    |  8037   |      ai      |    private     |
|       copyparty       |   u410    |  3210   |    files     |    private     |
|          dns          |  oracle   |    -    |      -       |    private     |
|        forgejo        |  oracle   |  3000   |     git      |  professional  |
|        grafana        |   duet    |  3030   |   grafana    |    private     |
|    home-assistant     |   u410    |  8123   |      ha      |    private     |
|        immich         |   u410    |  2283   |    photos    |     public     |
|       jellyfin        |   u410    |  8096   |    media     |     public     |
|        lidarr         |   u410    |  8686   |    lidarr    |    private     |
|      linkwarden       |   u410    |  9183   |     link     |    private     |
|        mealie         |  oracle   |  9876   |   cooking    |     public     |
|       navidrome       |   u410    |  4533   |    music     |     public     |
|       nextcloud       |     -     |    -    |      -       |    private     |
|        nix-pr         |  oracle   |  8733   |     prs      |    private     |
|         ntfy          |  oracle   |  4198   |     ntfy     |     public     |
|      prometheus       |   duet    |  9090   |  prometheus  |    private     |
|       prowlarr        |     -     |  9696   |   prowlarr   |    private     |
|      qbittorrent      |     -     |  7877   |   torrent    |    private     |
|        radarr         |   u410    |  7878   |    radarr    |    private     |
|       searchix        |  oracle   |  51313  |   searchix   |    private     |
|         seerr         |     -     |  5055   |    seerr     |    private     |
|         share         |  oracle   |    -    |    share     |     public     |
|         site          |  oracle   |    -    |      -       |    private     |
|         slskd         |   u410    |  5030   |    slskd     |    private     |
|        sonarr         |   u410    |  8989   |    sonarr    |    private     |
|      sports-ntfy      |  oracle   |    -    |      -       |     public     |
|          t3           |  oracle   |  3773   |      t3      |    private     |
|      vaultwarden      |  oracle   |  8222   |    vault     |    private     |
