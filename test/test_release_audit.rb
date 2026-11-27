# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "jekyll"
require "jekyll/release_audit"

class TestReleaseAudit < Minitest::Test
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
end