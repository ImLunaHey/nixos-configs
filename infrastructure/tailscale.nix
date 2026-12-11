# Existing, persistent node addresses. Re-enrolment requires reviewing callers.
{
  gateway = "100.91.55.91";
  lake = "100.94.132.48";
  nova = "100.106.184.73";
  tower = "100.75.169.97";
  pulsar = "100.117.220.119";
  comet = "100.120.5.114";

  # MagicDNS names are independent of each device's current LAN address.
  telemetryNames = {
    lake = "lake.tail3275e2.ts.net";
    nova = "nova.tail3275e2.ts.net";
    gateway = "gateway.tail3275e2.ts.net";
    pulsar = "pulsar.tail3275e2.ts.net";
    comet = "lunas-macbook-pro-2.tail3275e2.ts.net";
  };
}
