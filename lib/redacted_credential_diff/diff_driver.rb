require "pathname"

module RedactedCredentialDiff
  # The git diff driver that renders credentials files through the
  # `redacted_credential_diff` command.
  #
  # Git splits a diff driver in two. The .gitattributes file is committed and
  # names the driver for each credentials file; the driver's command lives in
  # each clone's own git config and cannot be committed. A checkout that has
  # not installed the command diffs the encrypted file as-is.
  class DiffDriver
    NAME = "redacted_credentials"

    # Rails' own driver prints decrypted credentials. It is pointed at the same
    # command so that branches still naming it in .gitattributes are covered.
    NAMES = [ NAME, "rails_credentials" ]

    # Git aborts the whole diff when a driver's command fails. The command
    # outlives the gem in each clone's git config, so where it cannot run, on a
    # branch that predates the gem or after the gem is removed, it prints the
    # file as stored instead.
    COMMAND = %(sh -c 'bundle exec redacted_credential_diff "$0" 2>/dev/null || cat "$0"')

    ATTRIBUTES = <<~END
      config/credentials/*.yml.enc diff=#{NAME}
      config/credentials.yml.enc diff=#{NAME}
    END

    # A .gitattributes line assigning any diff driver to a credentials file.
    ASSIGNMENT = %r{\Aconfig/credentials\S*\.yml\.enc\s+diff=}

    def initialize(root)
      @root = Pathname(root)
    end

    # Defines the driver in this clone's git config.
    def install
      return unless checkout?

      NAMES.each { |name| git "config", "diff.#{name}.textconv", COMMAND }
    end

    def installed?
      NAMES.all? { |name| command_for(name) == COMMAND }
    end

    # Removes the driver from this clone's git config. A name that has since
    # been given another command is left alone.
    def uninstall
      NAMES.each { |name| git "config", "--unset", "diff.#{name}.textconv" if ours?(name) }
    end

    # Names the driver for the credentials files in .gitattributes, replacing
    # any driver already assigned to them.
    def enroll
      gitattributes.write(unassigned_attributes + ATTRIBUTES)
    end

    # Leaves the credentials files with no diff driver in .gitattributes, which
    # is how Rails generates a project.
    def unenroll
      gitattributes.write(unassigned_attributes) if gitattributes.file?
    end

    private
      def checkout?
        @root.join(".git").exist?
      end

      def command_for(name)
        git("config", "--get", "diff.#{name}.textconv").strip
      end

      # True for any command this gem has installed, including earlier forms of it.
      def ours?(name)
        command_for(name).include?("redacted_credential_diff")
      end

      # The existing .gitattributes without any diff driver for credentials files.
      def unassigned_attributes
        return "" unless gitattributes.file?

        gitattributes.read.lines(chomp: true).grep_v(ASSIGNMENT).map { |line| "#{line}\n" }.join
      end

      def gitattributes
        @root.join(".gitattributes")
      end

      def git(*arguments)
        IO.popen([ "git", *arguments ], chdir: @root.to_s, err: File::NULL, &:read)
      rescue Errno::ENOENT
        ""
      end
  end
end
