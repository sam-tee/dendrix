{self, ...}: {
  flake.modules.nixos.grafana = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) attrNames attrValues concatMapStringsSep concatStringsSep filter imap0 listToAttrs mkTsIp nameValuePair recursiveUpdate replaceStrings;
    inherit (self.services) loki;
    logs = {
      type = "loki";
      uid = "loki";
    };
    cloudflare = {
      type = "yesoreyeram-infinity-datasource";
      uid = "cloudflare";
    };
    # The IP exclusion is anchored and grouped because Loki treats an empty
    # pattern, the box's default, as matching every address. No pattern can
    # hide a substring yet match nothing when empty, so the network box's
    # emptiness is tested through a throwaway label instead.
    requests = concatStringsSep " | " [
      ''{job="caddy", site=~"$site"}''
      ''client_ip !~ "$traffic"''
      ''client_ip = "" or client_ip !~ "^($exclude)$"''
      ''network =~ "(?i).*($network).*"''
      "label_format hide_networks=`$hideNetworks`"
      ''hide_networks = "" or network !~ "(?i).*($hideNetworks).*"''
      "drop hide_networks"
    ];
    serverIPs = self.hosts |> attrValues |> map (host: host.publicIP) |> filter (ip: ip != null);
    # Character classes rather than backslashes, so the regex passes through
    # Grafana's variable substitution and LogQL string quoting unchanged.
    ownTraffic = concatStringsSep "|" (
      map (replaceStrings ["."] ["[.]"]) serverIPs
      ++ ["100[.](6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])[.].*" "fd7a:115c:a1e0:.*"]
    );
    ownDomains = self.domains |> attrValues |> concatMapStringsSep "|" (replaceStrings ["."] ["\\."]);
    # Crawlers and the Nix cache make almost every raw URL unique, which
    # breaks Loki's per-query series limit, so pages are grouped by their
    # first two segments with hash-like segments folded into `:id`.
    pageParser = concatStringsSep " | " [
      ''uri="request.uri"''
      ''label_format page=`{{ regexReplaceAll "[0-9A-Za-z_-]{20,}" .uri ":id" }}`''
      ''label_format page=`{{ regexReplaceAll "^(/[^/?#]*(/[^/?#]*)?).*$" .page "''${1}" }}`''
    ];

    # samtee.party is tailnet-only and never proxied, so Cloudflare sees none
    # of its traffic.
    cloudflareZones = {
      "1df451cc3e8c3c8f4363544ea90e3c07" = self.domains.public;
      "4be7b4591e602c6a4457f538a1e57d33" = self.domains.professional;
    };
    # Free plans only get Cloudflare's sampled request dataset beyond three
    # days, so every panel reads that and sums its estimated counts.
    cloudflareTarget = {
      format,
      dimensions,
      fields,
      columns,
      limit,
      orderBy ? "",
    }: {
      refId = "A";
      datasource = cloudflare;
      type = "graphql";
      source = "url";
      parser = "backend";
      inherit format;
      url = "https://api.cloudflare.com/client/v4/graphql";
      url_options = {
        method = "POST";
        body_type = "graphql";
        body_content_type = "application/json";
        body_graphql_query = ''
          {viewer{zones(filter:{zoneTag_in:[${concatMapStringsSep "," (zone: ''"${zone}"'') (attrNames cloudflareZones)}]}){
            zoneTag
            httpRequestsAdaptiveGroups(limit:${toString limit}${orderBy}, filter:{
              datetime_geq:"''${__from:date:iso}", datetime_lt:"''${__to:date:iso}",
              userAgent_neq:"${self.probeUserAgent}", userAgent_notlike:"Blackbox-Exporter%"
            }){count dimensions{${dimensions}}}
          }}}
        '';
      };
      root_selector = ''data.viewer.zones.($zone := $lookup(${builtins.toJSON cloudflareZones}, zoneTag); httpRequestsAdaptiveGroups.{"zone": $zone, ${fields}, "requests": count})'';
      columns =
        [
          {
            selector = "zone";
            text = "Zone";
            type = "string";
          }
        ]
        ++ columns
        ++ [
          {
            selector = "requests";
            text = "Requests";
            type = "number";
          }
        ];
    };

    cloudflareTable = title: target: {
      inherit title;
      type = "table";
      datasource = cloudflare;
      targets = [target];
      transformations = [
        {
          id = "organize";
          options.indexByName = target.columns |> imap0 (index: column: nameValuePair column.text index) |> listToAttrs;
        }
        {
          id = "sortBy";
          options.sort = [
            {
              field = "Requests";
              desc = true;
            }
          ];
        }
      ];
    };

    timeseries = title: datasource: unit: targets: {
      inherit title datasource targets;
      type = "timeseries";
      fieldConfig.defaults = {
        inherit unit;
        custom = {
          drawStyle = "bars";
          stacking.mode = "normal";
          fillOpacity = 80;
        };
      };
      options.legend = {
        displayMode = "list";
        placement = "right";
      };
    };

    topTable = title: datasource: expr: {
      inherit title datasource;
      type = "table";
      targets = [
        {
          inherit expr;
          refId = "A";
          instant = true;
          queryType = "instant";
          format = "table";
        }
      ];
      transformations = [
        {
          id = "organize";
          options = {
            excludeByName.Time = true;
            renameByName."Value #A" = "Requests";
          };
        }
        {
          id = "sortBy";
          options.sort = [
            {
              field = "Requests";
              desc = true;
            }
          ];
        }
      ];
    };

    rangeTarget = legendFormat: expr: {
      inherit expr legendFormat;
      refId = "A";
    };

    countBy = labels: parser: ''
      topk(20, sum by (${labels}) (count_over_time(${requests} | json ${parser} [$__range])))
    '';

    panelRows = [
      [
        (timeseries "Requests by site" logs "short" [
          (rangeTarget "{{site}}" ''sum by (site) (count_over_time(${requests} [$__auto]))'')
        ])
        (timeseries "Server errors by site" logs "short" [
          (rangeTarget "{{site}}" ''sum by (site) (count_over_time(${requests} | json status="status" | status >= 500 [$__auto]))'')
        ])
      ]
      [
        (timeseries "Responses by status" logs "short" [
          (rangeTarget "{{status}}" ''sum by (status) (count_over_time(${requests} | json status="status" [$__auto]))'')
        ])
        (recursiveUpdate
          (timeseries "p95 response time by site (excluding downloads of 1 MiB or more)" logs "s" [
            (rangeTarget "{{site}}" ''quantile_over_time(0.95, ${requests} | json duration="duration", status="status", size="size" | status != 101 | size < 1048576 | unwrap duration [$__auto]) by (site)'')
          ])
          {
            fieldConfig.defaults.custom = {
              drawStyle = "line";
              stacking.mode = "none";
              fillOpacity = 0;
            };
          })
      ]
      [
        (topTable "Top pages" logs (countBy "site, page" pageParser))
        (topTable "Top external referrers" logs
          (countBy "referer" ''referer="request.headers.Referer[0]" | referer != "" | referer !~ `https?://([^/]*\.)?(${ownDomains})(/.*)?`''))
      ]
      [
        (topTable "Top visitors" logs ''topk(20, sum by (client_ip, network) (count_over_time(${requests} [$__range])))'')
        (topTable "Top user agents" logs (countBy "agent" ''agent="request.headers[\"User-Agent\"][0]"''))
      ]
      [
        (topTable "Top networks" logs
          ''topk(20, sum by (network) (count_over_time(${requests} | network != "" [$__range])))'')
        (timeseries "Requests by network (top 10)" logs "short" [
          (rangeTarget "{{network}}" ''topk(10, sum by (network) (count_over_time(${requests} | network != "" [$__auto])))'')
        ])
      ]
      [
        (topTable "Visitor countries" logs
          ''topk(20, sum by (country) (count_over_time(${requests} | country != "" [$__range])))'')
        (cloudflareTable "Cloudflare visitor countries" (cloudflareTarget {
          format = "table";
          dimensions = "clientCountryName";
          fields = ''"country": dimensions.clientCountryName'';
          columns = [
            {
              selector = "country";
              text = "Country";
              type = "string";
            }
          ];
          limit = 20;
          orderBy = ", orderBy:[count_DESC]";
        }))
      ]
      [
        (timeseries "Cloudflare requests by zone (includes Pages sites)" cloudflare "short" [
            (cloudflareTarget {
              format = "table";
              dimensions = "datetimeHour";
              fields = ''"time": dimensions.datetimeHour'';
              columns = [
                {
                  selector = "time";
                  text = "Time";
                  type = "timestamp";
                }
              ];
              limit = 10000;
            })
          ]
          // {
            transformations = [
              {
                id = "partitionByValues";
                options = {
                  fields = ["Zone"];
                  keepFields = false;
                  naming.asLabels = false;
                };
              }
            ];
          })
        (cloudflareTable "Cloudflare top paths" (cloudflareTarget {
          format = "table";
          dimensions = "clientRequestHTTPHost clientRequestPath";
          fields = ''"path": dimensions.clientRequestHTTPHost & dimensions.clientRequestPath'';
          columns = [
            {
              selector = "path";
              text = "Path";
              type = "string";
            }
          ];
          limit = 20;
          orderBy = ", orderBy:[count_DESC]";
        }))
      ]
    ];

    rowHeight = 9;
    gridPanels =
      panelRows
      |> imap0 (row: panels: let
        width = 24 / builtins.length panels;
      in
        imap0 (column: panel:
          panel
          // {
            gridPos = {
              x = column * width;
              y = row * rowHeight;
              w = width;
              h = rowHeight;
            };
          })
        panels)
      |> builtins.concatLists;

    logPanel = {
      title = "Requests";
      type = "logs";
      datasource = logs;
      gridPos = {
        x = 0;
        y = builtins.length panelRows * rowHeight;
        w = 24;
        h = 14;
      };
      targets = [
        {
          refId = "A";
          expr = requests;
        }
      ];
      options = {
        prettifyLogMessage = true;
        sortOrder = "Descending";
      };
    };

    textBox = name: label: description: {
      inherit name label description;
      type = "textbox";
      query = "";
      current = {
        text = "";
        value = "";
      };
    };

    sitesDashboard = pkgs.writeText "sites.json" (builtins.toJSON {
      uid = "sites";
      title = "Sites";
      schemaVersion = 39;
      refresh = "5m";
      time = {
        from = "now-24h";
        to = "now";
      };
      templating.list = [
        {
          name = "site";
          label = "Site";
          type = "query";
          datasource = logs;
          query = ''label_values({job="caddy"}, site)'';
          refresh = 2;
          multi = true;
          includeAll = true;
          allValue = ".+";
          current = {
            text = "All";
            value = "$__all";
          };
        }
        {
          name = "traffic";
          label = "Traffic";
          description = "External only hides the servers' own requests and the tailnet.";
          type = "custom";
          # The "all" value is one no address matches, since Loki treats an
          # empty pattern as matching every address.
          query = "All requests : none,External only : ${ownTraffic}";
          current = {
            text = "All requests";
            value = "none";
          };
        }
        (textBox "exclude" "Exclude IPs" "Visitor IPs to hide, as a regex matched against the whole address; separate several with |.")
        (textBox "network" "Network" "Only show networks whose owner name contains this, ignoring case; a regex, so separate several with |, e.g. google|microsoft.")
        (textBox "hideNetworks" "Hide networks" "Hide networks whose owner name contains this, ignoring case; a regex, so separate several with |, e.g. facebook|semrush (Meta is listed as Facebook).")
      ];
      panels = gridPanels ++ [logPanel];
    });
  in {
    # Anonymous viewers can send their own queries through any datasource,
    # so this token must only be able to read analytics.
    sops.secrets.cloudflareAnalyticsToken = {
      owner = config.users.users.grafana.name;
      restartUnits = ["grafana.service"];
    };
    # Installed at startup rather than through declarativePlugins, which makes
    # the plugin directory read-only and stops Grafana installing its own
    # Loki and Prometheus datasource plugins there.
    services.grafana.settings.plugins.preinstall_sync = "yesoreyeram-infinity-datasource@${pkgs.grafanaPlugins.yesoreyeram-infinity-datasource.version}";
    services.grafana.provision = {
      datasources.settings.datasources = [
        {
          name = "Loki";
          inherit (logs) type uid;
          url = "http://${mkTsIp loki.host}:${toString loki.port}";
        }
        {
          name = "Cloudflare";
          inherit (cloudflare) type uid;
          jsonData = {
            auth_method = "bearerToken";
            allowedHosts = ["https://api.cloudflare.com/client/v4/graphql"];
          };
          secureJsonData.bearerToken = "$__file{${config.sops.secrets.cloudflareAnalyticsToken.path}}";
        }
      ];
      dashboards.settings.providers = [
        {
          name = "sites";
          options.path = pkgs.linkFarm "grafana-sites-dashboards" {"sites.json" = sitesDashboard;};
        }
      ];
    };
  };
}
