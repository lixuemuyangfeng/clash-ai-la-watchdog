#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "time"
require "yaml"

APP_DIR = File.expand_path(
  "~/Library/Application Support/io.github.clash-verge-rev.clash-verge-rev"
)
PROFILES_DIR = File.join(APP_DIR, "profiles")
PROFILES_META = File.join(APP_DIR, "profiles.yaml")
GENERATED_CONFIG = File.join(APP_DIR, "clash-verge.yaml")
LOG_PATH = File.expand_path(
  "~/Library/Logs/com.codex.clash-ai-la-watchdog.log"
)
STATE_PATH = File.join(APP_DIR, "codex-watchdog", "state.yaml")

AI_GROUP = "AI-洛杉矶"
OVERSEAS_GROUP = "海外自动选择"
TEST_URL = "https://www.gstatic.com/generate_204"
INTERVAL = 300
LA_NODE_PATTERN = /洛杉|洛杉磯|洛杉矶|Los\s*Angeles|\bLA\b|California|加州/i

AI_RULES = [
  "DOMAIN-SUFFIX,openai.com,#{AI_GROUP}",
  "DOMAIN-SUFFIX,chatgpt.com,#{AI_GROUP}",
  "DOMAIN-SUFFIX,oaistatic.com,#{AI_GROUP}",
  "DOMAIN-SUFFIX,oaiusercontent.com,#{AI_GROUP}",
  "DOMAIN-SUFFIX,anthropic.com,#{AI_GROUP}",
  "DOMAIN-SUFFIX,claude.ai,#{AI_GROUP}"
].freeze

OVERSEAS_RULE_SETS = %w[google gfw tld-not-cn proxy telegramcidr].freeze

SCRIPT_OVERRIDE = <<~JS
  // Managed by com.codex.clash-ai-la-watchdog.
  // Runs after the remote subscription is loaded, so subscription refreshes
  // keep AI/API traffic on Los Angeles nodes and other overseas traffic on auto.

  function main(config, profileName) {
    const aiGroupName = "AI-洛杉矶";
    const overseasGroupName = "海外自动选择";
    const testUrl = "https://www.gstatic.com/generate_204";
    const interval = 300;

    const proxies = Array.isArray(config.proxies) ? config.proxies : [];
    const proxyNames = proxies.map((proxy) => proxy.name).filter(Boolean);
    const laNodes = proxyNames.filter((name) =>
      /洛杉|洛杉磯|洛杉矶|Los\\s*Angeles|\\bLA\\b|California|加州/i.test(name)
    );

    if (proxyNames.length === 0 || laNodes.length === 0) {
      return config;
    }

    const aiGroup = {
      name: aiGroupName,
      type: "url-test",
      proxies: laNodes,
      url: testUrl,
      interval,
      tolerance: 100,
      timeout: 5000,
    };

    const overseasGroup = {
      name: overseasGroupName,
      type: "url-test",
      proxies: proxyNames,
      url: testUrl,
      interval,
      tolerance: 200,
      timeout: 5000,
    };

    config["proxy-groups"] = [aiGroup, overseasGroup];

    const aiRules = [
      `DOMAIN-SUFFIX,openai.com,${aiGroupName}`,
      `DOMAIN-SUFFIX,chatgpt.com,${aiGroupName}`,
      `DOMAIN-SUFFIX,oaistatic.com,${aiGroupName}`,
      `DOMAIN-SUFFIX,oaiusercontent.com,${aiGroupName}`,
      `DOMAIN-SUFFIX,anthropic.com,${aiGroupName}`,
      `DOMAIN-SUFFIX,claude.ai,${aiGroupName}`,
    ];

    const aiDomainPattern =
      /^DOMAIN-SUFFIX,(openai\\.com|chatgpt\\.com|oaistatic\\.com|oaiusercontent\\.com|anthropic\\.com|claude\\.ai),/;
    const overseasRuleSets = new Set(["google", "gfw", "tld-not-cn", "proxy", "telegramcidr"]);

    const originalRules = Array.isArray(config.rules) ? config.rules : [];
    const rewrittenRules = originalRules
      .filter((rule) => typeof rule === "string" && !aiDomainPattern.test(rule))
      .map((rule) => {
        const match = rule.match(/^RULE-SET,([^,]+),/);
        if (match && overseasRuleSets.has(match[1])) {
          return `RULE-SET,${match[1]},${overseasGroupName}`;
        }
        if (rule.startsWith("MATCH,")) {
          return `MATCH,${overseasGroupName}`;
        }
        return rule;
      });

    config.rules = [...aiRules, ...rewrittenRules];
    return config;
  }
JS

def log(message)
  FileUtils.mkdir_p(File.dirname(LOG_PATH))
  File.open(LOG_PATH, "a") do |file|
    file.puts("#{Time.now.iso8601} #{message}")
  end
  puts message
end

def load_yaml(path)
  YAML.load_file(path)
rescue Psych::SyntaxError, Errno::ENOENT => e
  log("skip invalid yaml #{path}: #{e.class} #{e.message}")
  nil
end

def file_signature(path)
  return { "path" => path, "exists" => false } unless path && File.exist?(path)

  stat = File.stat(path)
  {
    "path" => path,
    "exists" => true,
    "mtime" => stat.mtime.to_f,
    "size" => stat.size
  }
end

def write_yaml_if_changed(path, data)
  rendered = data.to_yaml
  return false if File.exist?(path) && File.read(path) == rendered

  backup = "#{path}.watchdog-bak-#{Time.now.strftime("%Y%m%d%H%M%S")}"
  FileUtils.cp(path, backup) if File.exist?(path)
  File.write(path, rendered)
  log("updated #{path}; backup=#{backup}")
  true
end

def current_profile_meta
  meta = load_yaml(PROFILES_META)
  return unless meta.is_a?(Hash)

  current_uid = meta["current"]
  items = meta["items"].is_a?(Array) ? meta["items"] : []
  current_item = items.find { |item| item["uid"] == current_uid }
  [meta, current_item, items]
end

def current_profile_path(current_item)
  file = current_item && current_item["file"]
  return unless file

  File.join(PROFILES_DIR, file)
end

def current_script_path(current_item, items)
  script_uid = current_item.dig("option", "script") if current_item
  script_item = items.find { |item| item["uid"] == script_uid } if script_uid
  script_file = script_item && script_item["file"]
  script_file ||= "sDdXh7ZPqj6a.js"
  File.join(PROFILES_DIR, script_file)
end

def state_signature(current_item, items)
  script_path = current_script_path(current_item, items)
  profile_path = current_profile_path(current_item)
  {
    "profiles_meta" => file_signature(PROFILES_META),
    "current_uid" => current_item && current_item["uid"],
    "current_profile_file" => current_item && current_item["file"],
    "current_script_uid" => current_item && current_item.dig("option", "script"),
    "current_script_file" => File.basename(script_path.to_s),
    "script_override" => file_signature(script_path),
    "current_profile" => file_signature(profile_path),
    "generated_config" => file_signature(GENERATED_CONFIG)
  }
end

def read_state
  return {} unless File.exist?(STATE_PATH)

  state = load_yaml(STATE_PATH)
  state.is_a?(Hash) ? state : {}
end

def write_state(signature)
  FileUtils.mkdir_p(File.dirname(STATE_PATH))
  File.write(STATE_PATH, signature.to_yaml)
end

def ensure_script_override(path)
  return false if File.exist?(path) && File.read(path) == SCRIPT_OVERRIDE

  backup = "#{path}.watchdog-bak-#{Time.now.strftime("%Y%m%d%H%M%S")}"
  FileUtils.cp(path, backup) if File.exist?(path)
  File.write(path, SCRIPT_OVERRIDE)
  log("updated script override #{path}; backup=#{backup}")
  true
end

def ensure_current_profile_uses_script(meta, current_item, items)
  return false unless meta && current_item

  existing_script_uid = current_item.dig("option", "script")
  return false if existing_script_uid

  script_item =
    items.find { |item| item["file"] == "sDdXh7ZPqj6a.js" } ||
    items.find { |item| item["type"] == "script" }
  return false unless script_item

  current_item["option"] ||= {}
  current_item["option"]["script"] = script_item["uid"]
  write_yaml_if_changed(PROFILES_META, meta)
end

def ai_rules_present?(rules)
  AI_RULES.all? { |rule| rules.include?(rule) }
end

def ensure_ai_config(path)
  config = load_yaml(path)
  return false unless config.is_a?(Hash)
  return false unless config["proxies"].is_a?(Array) && config["rules"].is_a?(Array)

  proxy_names = config["proxies"].map { |proxy| proxy["name"] }.compact
  la_nodes = proxy_names.select { |name| name.match?(LA_NODE_PATTERN) }
  return false if proxy_names.empty? || la_nodes.empty?

  changed = false
  wanted_groups = [
    {
      "name" => AI_GROUP,
      "type" => "url-test",
      "proxies" => la_nodes,
      "url" => TEST_URL,
      "interval" => INTERVAL,
      "tolerance" => 100,
      "timeout" => 5000
    },
    {
      "name" => OVERSEAS_GROUP,
      "type" => "url-test",
      "proxies" => proxy_names,
      "url" => TEST_URL,
      "interval" => INTERVAL,
      "tolerance" => 200,
      "timeout" => 5000
    }
  ]

  unless config["proxy-groups"] == wanted_groups
    config["proxy-groups"] = wanted_groups
    changed = true
  end

  rules = config["rules"]
  rewritten = rules
    .reject { |rule| rule.is_a?(String) && rule.match?(/\ADOMAIN-SUFFIX,(openai\.com|chatgpt\.com|oaistatic\.com|oaiusercontent\.com|anthropic\.com|claude\.ai),/) }
    .map do |rule|
      if rule.is_a?(String) && (match = rule.match(/\ARULE-SET,([^,]+),/)) && OVERSEAS_RULE_SETS.include?(match[1])
        "RULE-SET,#{match[1]},#{OVERSEAS_GROUP}"
      elsif rule.is_a?(String) && rule.start_with?("MATCH,")
        "MATCH,#{OVERSEAS_GROUP}"
      else
        rule
      end
    end
  wanted_rules = AI_RULES + rewritten

  unless rules == wanted_rules && ai_rules_present?(rules)
    config["rules"] = wanted_rules
    changed = true
  end

  write_yaml_if_changed(path, config) if changed
end

force = ARGV.include?("--force")

meta, current_item, items = current_profile_meta
unless current_item
  log("no current Clash Verge profile found")
  exit 1
end

initial_signature = state_signature(current_item, items)
unless force
  previous_signature = read_state["signature"]
  exit 0 if previous_signature == initial_signature
end

changed = false
changed = ensure_current_profile_uses_script(meta, current_item, items) || changed
changed = ensure_script_override(current_script_path(current_item, items)) || changed

[current_profile_path(current_item), GENERATED_CONFIG].compact.each do |path|
  changed = ensure_ai_config(path) || changed
end

meta, current_item, items = current_profile_meta
write_state("signature" => state_signature(current_item, items), "updated_at" => Time.now.iso8601)

if changed
  log("watchdog repaired Clash AI routing")
elsif force
  log("watchdog ok")
end
