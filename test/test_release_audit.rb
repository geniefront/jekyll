# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "jekyll"
require "jekyll/release_audit"

class TestReleaseAudit < Minitest::Test
  def test_report_groups_paths_and_escapes_html
    Dir.mktmpdir do |root|
      site = Struct.new(:source).new(root)
      cache = Jekyll::ReleaseAudit.cache_path(site)
      baseline = { "version" => 1, "files" => { "old.html" => "a", "index.html" => "b" } }
      current = { "version" => 1, "files" => { "index.html" => "c", "<new>.html" => "d" } }
      assert_equal({ "Added" => ["<new>.html"], "Changed" => ["index.html"],
                     "Removed" => ["old.html"] }, Jekyll::ReleaseAudit.compare(baseline, current))
      Jekyll::ReleaseAudit.write_file(File.join(cache, "baseline.json"), JSON.generate(baseline))
      Jekyll::ReleaseAudit.write_report(site, current)
      data = File.read(File.join(cache, "release-diff.html"))
      assert_includes data, "Added (1)"
      assert_includes data, "&lt;new&gt;.html"
      refute_includes data, "<new>"
    end
  end

  def test_manifest_is_reproducible_and_outside_published_destination
    Dir.mktmpdir do |root|
      File.write(File.join(root, "index.md"), "---\n---\n# Release notes\n")
      File.write(File.join(root, "robots.txt"), "User-agent: *\n")
      destination = File.join(root, "_site")
      site = Jekyll::Site.new(Jekyll.configuration(
        "source" => root,
        "destination" => destination,
        "release_audit" => true,
        "quiet" => true,
      ))
      manifest = File.join(Jekyll::ReleaseAudit.cache_path(site), "release-mainfest.json")
      site.process
      first_build = File.read(manifest)
      site.process
      assert_equal first_build, File.read(manifest)
      files = JSON.parse(first_build).fetch("files")
      assert_equal ["index.html", "robots.txt"], files.keys
      assert_equal Digest::SHA256.file(File.join(destination, "index.html")).hexdigest, files["index.html"]
      refute_path_exists File.join(destination, "release-mainfest.json")
    end
  end

  def test_report_is_removed_if_baseline_is_missing
    Dir.mktmpdir do |root|
      site = Struct.new(:source).new(root)
      cache = Jekyll::ReleaseAudit.cache_path(site)
      report_file = File.join(cache, "release-diff.html")
      FileUtils.mkdir_p(cache)
      File.write(report_file, "report")
      Jekyll::ReleaseAudit.write_report(site, { "version" => 1, "files" => {} })
      refute_path_exists report_file
    end
  end
end
