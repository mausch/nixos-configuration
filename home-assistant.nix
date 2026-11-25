{ system }:
{
  users.users.zigbee2mqtt.extraGroups = [ "dialout" ];

  services.zigbee2mqtt = {
    enable = true;
    settings = {

       # Home Assistant integration (MQTT discovery)
       # homeassistant = false;

        # allow new devices to join
        permit_join = true;

        # MQTT settings
        mqtt = {
          # MQTT base topic for zigbee2mqtt MQTT messages
          base_topic = "zigbee2mqtt";
          # MQTT server URL
          server = "mqtt://127.0.0.1:1883";
          # MQTT server authentication, uncomment if required:
          # user = "zigbee";
        };

        # Serial settings
        serial = {
          port = "/dev/ttyUSB0";
          adapter = "zstack";
        };

        # you own network key,
        # 16 numbers between 0 and 255
        # see https://www.zigbee2mqtt.io/how_tos/how_to_secure_network.html
        # advanced.network_key = import <secrets/home-assistant/zigbee/networkKey>;
        advanced = {
          log_output = [ "console" ];
          channel = 11;
          transmit_power = 15;
        };

        # advanced.pan_id = 1337;

        # add last seen information
        # advanced.last_seen = "ISO_8601_local";

        # configure web ui
        frontend.port = 9666;
        frontend.host = "0.0.0.0";
        # experimental.new_api = true;
    };
  };

  services.mosquitto = {
    enable = true;
    listeners = [ {
      acl = [ "pattern readwrite #" ];
      omitPasswordAuth = true;
      settings.allow_anonymous = true;
    } ];
  };

  services.home-assistant = {
    enable = true;

    lovelaceConfig = {
      title = "Home";
      views = [
        {
          title = "Home";
          path = "home";
          icon = "mdi:home";
          type = "sections";
          max_columns = 3;
          sections = [
            {
              type = "grid";
              title = "Lights";
              cards = [
                {
                  type = "tile";
                  entity = "light.living";
                  name = "Living";
                  features = [ { type = "light-brightness"; } ];
                }
                {
                  type = "tile";
                  entity = "light.panel";
                  name = "Panel";
                  features = [ { type = "light-brightness"; } ];
                }
                {
                  type = "tile";
                  entity = "light.mauricio_lights";
                  name = "Mauricio";
                  features = [ { type = "light-brightness"; } ];
                }
              ];
            }
            {
              type = "grid";
              title = "Computers";
              cards = [
                {
                  type = "tile";
                  entity = "switch.dell_tower";
                  name = "Dell Tower";
                  features = [ { type = "toggle"; } ];
                }
                {
                  type = "tile";
                  entity = "switch.synergy_server";
                  name = "Synergy Server";
                  features = [ { type = "toggle"; } ];
                }
                {
                  type = "tile";
                  entity = "switch.ryoga";
                  name = "Ryoga";
                  features = [ { type = "toggle"; } ];
                }
              ];
            }
          ];
        }
      ];
    };

    config = {
      # discovery = {};
      mqtt = {
        # https://community.home-assistant.io/t/mqtt-after-upgrading-to-home-assistant-version-2023-4-3-mosquito-broker-stopped-working/559664/7
        # broker = "localhost";
        # username = "homeassistant";
      };
      config = {};
      mobile_app = {};
      wake_on_lan = {};
      switch = [
        {
          platform = "wake_on_lan";
          name = "Dell Tower";
          mac = "3c:78:95:84:49:29";
          host = "192.168.1.235";
        }
        {
          platform = "wake_on_lan";
          name = "Synergy Server";
          mac = "f8:16:54:e1:fd:48";
          host = "192.168.1.93";
        }
        {
          platform = "wake_on_lan";
          name = "Ryoga";
          mac = "24:ee:9a:1a:40:d7";
          host = "192.168.1.216";
        }
      ];
      intent = {};
      light = [
        {
          platform = "group";
          name = "mauricio-lights";
          entities = [
            "light.0x7cb03eaa00ac3e80"
            "light.0x7cb03eaa00af44b5"
            "light.0x7cb03eaa00af7b86"
            "light.0x7cb03eaa0a00cb82"
            "light.0xec1bbdfffeb1847f"
            "light.0xec1bbdfffeb198c2"
          ];
        }
        {
          platform = "group";
          name = "living";
          entities = [
            "light.0xf0d1b8000018ee7b"
            "light.0xf0d1b80000190447"
            "light.0xf0d1b80000191147"
          ];
        }
        {
          platform = "group";
          name = "panel";
          entities = [ "light.0xf0d1b8000013d16f" ];
        }
      ];
      lovelace.dashboards.nixos-lovelace = {
        mode = "yaml";
        filename = "ui-lovelace.yaml";
        title = "Home";
        icon = "mdi:home";
        show_in_sidebar = true;
      };
#      samsungtv = {
#        host = "192.168.0.7";
#      };
      sun = {};
      http = {
        server_host = "0.0.0.0";
        server_port = 8123;
      };
      frontend = {};
      homeassistant = {
        name = "Home";
        unit_system = "metric";
        time_zone = "UTC";
      };
      "automation ui" = "!include automations.yaml";
      "automation smartd" = [
        {
          id = "smartd-mqtt";
          alias = "smartd disk alert";
          triggers = [
            {
              trigger = "mqtt";
              topic = "smartd/buchu";
            }
          ];
          actions = [
            {
              action = "notify.mobile_app_sm_s911u";
              data = {
                title = "Disk problem on buchu";
                message = "{{ trigger.payload }}";
                data = {
                  ttl = 0;
                  priority = "high";
                  group = "smartd";
                };
              };
            }
          ];
        }
      ];
    };
  };
}
