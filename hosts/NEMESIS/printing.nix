{...}: {
  # The virtual printer itself runs as the `paperless-printer` service in
  # shockwaves-lab. What has to live on the host is the mDNS advertisement: the
  # container has no D-Bus/avahi of its own, and running a second avahi inside
  # it would fight this one for port 5353.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
    publish = {
      enable = true;
      addresses = true;
    };
  };

  # iOS and macOS only list printers whose DNS-SD record carries URF, and
  # Android's Default Print Service needs the PWG raster format advertised.
  # Neither key is something cupsd emits for this queue, so the record is
  # declared by hand. Keep `rp` in step with PRINTER_NAME in the compose file.
  environment.etc."avahi/services/paperless-printer.service".text = ''
    <?xml version="1.0" standalone='no'?>
    <!DOCTYPE service-group SYSTEM "avahi-service.dtd">
    <service-group>
      <name replace-wildcards="yes">Paperless @ %h</name>
      <service>
        <type>_ipp._tcp</type>
        <subtype>_universal._sub._ipp._tcp</subtype>
        <subtype>_print._sub._ipp._tcp</subtype>
        <port>631</port>
        <txt-record>txtvers=1</txt-record>
        <txt-record>qtotal=1</txt-record>
        <txt-record>rp=printers/paperless</txt-record>
        <txt-record>ty=Paperless</txt-record>
        <txt-record>adminurl=http://%h:631/printers/paperless</txt-record>
        <txt-record>note=Print to Paperless</txt-record>
        <txt-record>pdl=application/pdf,application/postscript,image/pwg-raster,image/urf</txt-record>
        <txt-record>URF=W8,SRGB24,CP255,RS600</txt-record>
        <txt-record>Color=T</txt-record>
        <txt-record>Duplex=F</txt-record>
        <txt-record>Transparent=T</txt-record>
        <txt-record>printer-state=3</txt-record>
      </service>
    </service-group>
  '';
}
