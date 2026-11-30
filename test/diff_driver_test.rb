require "test_helper"
require "tmpdir"

class DiffDriverTest < Minitest::Test
  COMMAND = RedactedCredentialDiff::DiffDriver::COMMAND

  def setup
    @root = Pathname(Dir.mktmpdir)
    system "git", "init", "--quiet", @root.to_s
    @driver = RedactedCredentialDiff::DiffDriver.new(@root)
  end

  def teardown
    @root.rmtree
  end

  def test_install_defines_the_driver_under_both_names
    refute @driver.installed?

    @driver.install

    assert @driver.installed?
    assert_equal COMMAND, config("diff.redacted_credentials.textconv")
    assert_equal COMMAND, config("diff.rails_credentials.textconv")
  end

  def test_install_replaces_an_earlier_form_of_the_command
    set_config "diff.redacted_credentials.textconv", "bundle exec redacted_credential_diff"

    refute @driver.installed?
    @driver.install

    assert_equal COMMAND, config("diff.redacted_credentials.textconv")
  end

  def test_the_command_prints_the_stored_file_where_the_gem_cannot_run
    @root.join(".gitattributes").write "sealed.enc diff=redacted_credentials\n"
    @root.join("sealed.enc").write "ciphertext\n"
    @driver.install

    assert_equal "ciphertext\n", without_the_gem { `git -C #{@root} diff --no-index --textconv /dev/null sealed.enc 2>&1` }[/^\+(?!\+).*\n/m].delete_prefix("+")
  end

  def test_uninstall_removes_the_driver_under_both_names
    @driver.install
    @driver.uninstall

    assert_empty config("diff.redacted_credentials.textconv")
    assert_empty config("diff.rails_credentials.textconv")
  end

  def test_uninstall_removes_an_earlier_form_of_the_command
    set_config "diff.rails_credentials.textconv", "bundle exec redacted_credential_diff"

    @driver.uninstall

    assert_empty config("diff.rails_credentials.textconv")
  end

  def test_uninstall_leaves_another_command_alone
    set_config "diff.rails_credentials.textconv", "bin/rails credentials:diff"

    @driver.uninstall

    assert_equal "bin/rails credentials:diff", config("diff.rails_credentials.textconv")
  end

  def test_install_replaces_the_decrypting_rails_driver
    set_config "diff.rails_credentials.textconv", "bin/rails credentials:diff"

    refute @driver.installed?
    @driver.install

    assert_equal COMMAND, config("diff.rails_credentials.textconv")
  end

  def test_install_does_nothing_outside_a_git_checkout
    Dir.mktmpdir do |directory|
      driver = RedactedCredentialDiff::DiffDriver.new(directory)
      driver.install

      refute driver.installed?
    end
  end

  def test_enroll_replaces_the_rails_entries
    @root.join(".gitattributes").write <<~END
      db/schema.rb linguist-generated
      config/credentials/*.yml.enc diff=rails_credentials
      config/credentials.yml.enc diff=rails_credentials
    END

    @driver.enroll

    assert_equal <<~END, @root.join(".gitattributes").read
      db/schema.rb linguist-generated
      config/credentials/*.yml.enc diff=redacted_credentials
      config/credentials.yml.enc diff=redacted_credentials
    END
  end

  def test_enroll_is_idempotent_and_creates_the_file
    2.times { @driver.enroll }

    assert_equal RedactedCredentialDiff::DiffDriver::ATTRIBUTES, @root.join(".gitattributes").read
  end

  def test_enroll_adds_a_missing_final_newline
    @root.join(".gitattributes").write "vendor/* linguist-vendored"

    @driver.enroll

    assert_equal "vendor/* linguist-vendored\n#{RedactedCredentialDiff::DiffDriver::ATTRIBUTES}", @root.join(".gitattributes").read
  end

  def test_unenroll_leaves_the_credentials_files_without_a_driver
    @root.join(".gitattributes").write "db/schema.rb linguist-generated\n"
    @driver.enroll

    @driver.unenroll

    assert_equal "db/schema.rb linguist-generated\n", @root.join(".gitattributes").read
  end

  def test_unenroll_does_not_create_the_file
    @driver.unenroll

    refute @root.join(".gitattributes").exist?
  end

  private
    def config(name)
      `git -C #{@root} config --get #{name}`.strip
    end

    def set_config(name, value)
      system "git", "-C", @root.to_s, "config", name, value
    end

    # Runs the block with Bundler pointed at a Gemfile that does not exist,
    # as on a branch that predates the gem.
    def without_the_gem
      gemfile, ENV["BUNDLE_GEMFILE"] = ENV["BUNDLE_GEMFILE"], "/nonexistent/Gemfile"
      yield
    ensure
      ENV["BUNDLE_GEMFILE"] = gemfile
    end
end
