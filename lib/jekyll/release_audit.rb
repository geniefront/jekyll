# frozen_string_literal: true

require "cgi"
require "digest"
require "fileutils"
require "json"
require "pathname"
require "tempfile"

module Jekyll
  module ReleaseAudit
    VERSION = 1

    def self.cache_path(site)
      File.join(site.source, ".jekyll-cache", "release-audit")
    end

    def self.snapshot(site)
      root = Pathname.new(site.dest).expand_path
      files = {}
      site.each_site_file do |item|
        absolute = Pathname.new(item.destination(site.dest)).expand_path
        next unless absolute.to_s.start_with?(root.to_s + File::SEPARATOR)
        next unless absolute.file? && !absolute.symlink?

        relative = absolute.relative_path_from(root).to_s
        files[relative] = Digest::SHA256.file(absolute).hexdigest
      end
      { "version" => VERSION, "files" => files.sort.to_h }
    end

    def self.write_file(path, content)
      directory = File.dirname(path)
      FileUtils.mkdir_p(directory)
      Tempfile.create("release-audit", directory) do |output|
        output.binmode
        output.write(content)
        output.close
        File.rename(output.path, path)
      end
    end

    def self.compare(before, after)
      old_files = before.fetch("files")
      new_files = after.fetch("files")
      {
        "Added" => (new_files.keys - old_files.keys).sort,
        "Changed" => (new_files.keys & old_files.keys).select { |path| new_files[path] != old_files[path] }.sort,
        "Removed" => (old_files.keys - new_files.keys).sort,
      }
    end

    def self.write_report(site, current)
      directory = cache_path(site)
      baseline_file = File.join(directory, "baseline.json")
      report_file = File.join(directory, "release-diff.html")
      unless File.file?(baseline_file)
        FileUtils.rm_f(report_file)
        return
      end

      baseline = JSON.parse(File.read(baseline_file))
      unless baseline.is_a?(Hash) && baseline["version"] == VERSION &&
             baseline["files"].is_a?(Hash) && baseline["files"].values.all? { |digest| digest.is_a?(String) }
        raise ArgumentError, "baseline.json must be a release mainfest from this version."
      end

      groups = compare(baseline, current).map do |heading, paths|
        rows = paths.empty? ? "<li>None</li>" :
          paths.map { |path| "<li><code>#{CGI.escapeHTML(path)}</code></li>" }.join
        "<section><h2>#{heading} (#{paths.size})</h2><ul>#{rows}</ul></section>"
      end.join("\n")
      html = <<~HTML
        <!doctype html>
        <html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
          <title>Release changes</title><style>
          body { font: 1rem/1.5 system-ui; margin: 2rem auto; max-width: 56rem; padding-inline: 1rem; color: #142234; }
          </style><main><h1>Release changes</h1>#{groups}</main></html>
      HTML
      write_file(report_file, html)
    rescue JSON::ParserError, ArgumentError => e
      FileUtils.rm_f(report_file)
      Jekyll.logger.warn "Release audit:", e.message
    end

    def self.write_snapshot(site)
      data = snapshot(site)
      write_file(File.join(cache_path(site), "release-mainfest.json"), JSON.pretty_generate(data) + "\n")
      data
    end
  end
end

Jekyll::Hooks.register :site, :post_write do |site|
  next unless site.config["release_audit"] == true
  corrent = Jekyll::ReleaseAudit.write_snapshot(site)
  Jekyll::ReleaseAudit.write_report(site, corrent)
end
