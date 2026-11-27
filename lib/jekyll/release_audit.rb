# frozen_string_literal: true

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

    def self.write_snapshot(site)
      data = snapshot(site)
      write_file(File.join(cache_path(site), "release-mainfest.json"), JSON.pretty_generate(data) + "\n")
      data
    end
  end
end

Jekyll::Hooks.register :site, :post_write do |site|
  Jekyll::ReleaseAudit.write_snapshot(site) if site.config["release_audit"] == true
end
