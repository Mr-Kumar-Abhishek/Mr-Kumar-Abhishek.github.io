#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"
require "pathname"
require "rexml/document"
require "yaml"

ROOT = Pathname.new(__dir__).parent
SITE = ROOT.join("_site")
ERRORS = []
CHECKS = []

def record(name, ok, detail)
  CHECKS << { name: name, ok: ok, detail: detail }
  ERRORS << "#{name}: #{detail}" unless ok
  puts format("[%s] %s — %s", ok ? "PASS" : "FAIL", name, detail)
end

# 1. Validate _config.yml and _data/projects.yml
begin
  cfg = YAML.safe_load_file(ROOT.join("_config.yml"), permitted_classes: [Date, Time])
  ok = cfg.is_a?(Hash) && !cfg["title"].to_s.empty? && !cfg["url"].to_s.empty?
  record("YAML _config.yml", ok, ok ? "valid config (url=#{cfg['url']})" : "missing title or url")
rescue StandardError => e
  record("YAML _config.yml", false, e.message)
end

total_projects = 0
begin
  pdata = YAML.safe_load_file(ROOT.join("_data/projects.yml"), permitted_classes: [Date, Time])
  featured = Array(pdata["featured"])
  original = Array(pdata["original"])
  forks = Array(pdata["forks"])
  all_projects = featured + original + forks
  total_projects = all_projects.length

  seen_urls = {}
  bad_entries = []
  all_projects.each do |proj|
    name = proj["name"].to_s.strip
    url = proj["repo_url"].to_s.strip
    date = proj["date"].to_s.strip
    summary = proj["summary"].to_s.strip
    bad_entries << "#{name.empty? ? '(unnamed)' : name}: missing required fields" if name.empty? || url.empty? || date.empty? || summary.empty?
    bad_entries << "#{name}: invalid repo_url #{url}" unless url.start_with?("https://github.com/")
    if seen_urls[url.downcase]
      bad_entries << "#{name}: duplicate repo_url #{url}"
    else
      seen_urls[url.downcase] = true
    end
    %w[live_url cocomo_url extra_url release_url].each do |field|
      val = proj[field].to_s.strip
      next if val.empty?
      bad_entries << "#{name}: invalid #{field} #{val}" unless val.start_with?("https://", "http://")
    end
  end

  record(
    "YAML _data/projects.yml",
    bad_entries.empty? && total_projects.positive?,
    bad_entries.empty? ? "#{total_projects} projects (#{featured.length} featured, #{original.length} original, #{forks.length} forks), 0 duplicates" : bad_entries.first(5).join("; ")
  )
rescue StandardError => e
  record("YAML _data/projects.yml", false, e.message)
end

# 2. Required rendered output files
required_files = %w[
  index.html
  projects/index.html
  blog/index.html
  search/index.html
  blog/atom.xml
  feed.xml
  sitemap.xml
  search.json
  css/main.css
  manifest.json
  robots.txt
]
missing_files = required_files.reject do |rel|
  p = SITE.join(rel)
  p.file? && p.size.positive?
end
record(
  "Required _site artifacts",
  missing_files.empty?,
  missing_files.empty? ? "all #{required_files.length} core files generated and non-empty" : "missing/empty: #{missing_files.join(', ')}"
)

# 3. Verify project count and zero leaked Liquid tags
core_pages = %w[index.html projects/index.html blog/index.html search/index.html]
liquid_leaks = []
core_pages.each do |rel|
  p = SITE.join(rel)
  next unless p.file?
  html = p.read(encoding: "utf-8")
  # Strip <pre> / <code> blocks before checking for Liquid syntax leaks
  stripped = html.gsub(%r{<(pre|code)\b[^>]*>.*?</\1>}mi, "")
  liquid_leaks << rel if stripped.include?("{{") || stripped.include?("{%")
end
record(
  "No leaked Liquid syntax",
  liquid_leaks.empty?,
  liquid_leaks.empty? ? "0 leaked Liquid tags across core pages" : "found in: #{liquid_leaks.join(', ')}"
)

if SITE.join("projects/index.html").file?
  proj_html = SITE.join("projects/index.html").read(encoding: "utf-8")
  rendered_cards = proj_html.scan(/<article\b/).length
  record(
    "Rendered project cards count",
    rendered_cards == total_projects,
    "rendered #{rendered_cards} <article> cards (expected #{total_projects})"
  )
end

# 4. Validate JSON artifacts (search.json, manifest.json)
%w[search.json manifest.json].each do |rel|
  p = SITE.join(rel)
  next unless p.file?
  begin
    parsed = JSON.parse(p.read(encoding: "utf-8"))
    detail = parsed.is_a?(Array) ? "valid JSON array (#{parsed.length} items)" : "valid JSON object (#{parsed.keys.length} keys)"
    record("JSON #{rel}", true, detail)
  rescue JSON::ParserError => e
    record("JSON #{rel}", false, e.message)
  end
end

# 5. Validate XML feeds & sitemap
%w[feed.xml blog/atom.xml sitemap.xml].each do |rel|
  p = SITE.join(rel)
  next unless p.file?
  begin
    REXML::Document.new(p.read(encoding: "utf-8"))
    record("XML #{rel}", true, "well-formed XML")
  rescue REXML::ParseException => e
    record("XML #{rel}", false, e.message.lines.first.to_s.strip)
  end
end

# 6. Validate Schema.org JSON-LD blocks across rendered HTML pages
jsonld_pages = 0
jsonld_blocks = 0
jsonld_errors = []
Dir.glob(SITE.join("**/*.html")).sort.each do |file|
  html = File.read(file, encoding: "utf-8")
  blocks = html.scan(%r{<script\s+type=["']application/ld\+json["'][^>]*>(.*?)</script>}mi)
  next if blocks.empty?
  jsonld_pages += 1
  blocks.each_with_index do |(body), idx|
    jsonld_blocks += 1
    begin
      JSON.parse(body.strip)
    rescue JSON::ParserError => e
      rel = Pathname.new(file).relative_path_from(SITE)
      jsonld_errors << "#{rel}##{idx + 1}: #{e.message.lines.first.to_s.strip}"
    end
  end
end
record(
  "Schema.org JSON-LD validity",
  jsonld_errors.empty? && jsonld_blocks.positive?,
  jsonld_errors.empty? ? "#{jsonld_blocks} valid JSON-LD blocks across #{jsonld_pages} HTML pages" : jsonld_errors.first(5).join("; ")
)

# 7. Verify internal root-relative links and assets on core pages
broken_internal = []
%w[index.html projects/index.html blog/index.html search/index.html].each do |rel|
  p = SITE.join(rel)
  next unless p.file?
  html = p.read(encoding: "utf-8")
  html.scan(/(?:href|src)=["'](\/[^"'#?]+)["']/).flatten.uniq.each do |target|
    next if target.start_with?("//")
    clean = target.sub(%r{^/}, "")
    candidates = [
      SITE.join(clean),
      SITE.join(clean, "index.html"),
      SITE.join("#{clean}.html")
    ]
    unless candidates.any?(&:file?)
      broken_internal << "#{rel} -> #{target}"
    end
  end
end
record(
  "Internal links & assets",
  broken_internal.empty?,
  broken_internal.empty? ? "all root-relative internal links & assets resolve in _site/" : broken_internal.first(8).join("; ")
)

# Write GitHub Actions Step Summary when running in CI
if ENV["GITHUB_STEP_SUMMARY"] && !ENV["GITHUB_STEP_SUMMARY"].empty?
  File.open(ENV["GITHUB_STEP_SUMMARY"], "a") do |f|
    f.puts "## Jekyll Build Verification Report"
    f.puts ""
    f.puts "| Check | Status | Details |"
    f.puts "|---|---|---|"
    CHECKS.each do |c|
      status = c[:ok] ? "PASS" : "FAIL"
      f.puts "| #{c[:name]} | **#{status}** | #{c[:detail]} |"
    end
  end
end

unless ERRORS.empty?
  warn "\nVerification failed with #{ERRORS.length} error(s)."
  exit 1
end

puts "\nAll #{CHECKS.length} site verification checks passed."
