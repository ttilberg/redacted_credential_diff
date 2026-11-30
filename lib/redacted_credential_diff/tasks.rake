namespace :redacted_credential_diff do
  desc "Assign the redacting diff driver to the credentials files in .gitattributes"
  task :enroll do
    driver = RedactedCredentialDiff::DiffDriver.new(Rails.root)
    driver.enroll
    driver.install

    puts "Credentials files now diff with their values redacted. Commit .gitattributes to enroll the rest of the team."
  end

  desc "Remove the redacting diff driver from .gitattributes and from this clone's git config"
  task :unenroll do
    driver = RedactedCredentialDiff::DiffDriver.new(Rails.root)
    driver.unenroll
    driver.uninstall

    puts <<~END
      Credentials files no longer have a diff driver. Commit .gitattributes and remove the gem from the Gemfile.

      Other clones keep the driver in their git config and diff the encrypted file until it is removed:

        git config --unset diff.redacted_credentials.textconv
        git config --unset diff.rails_credentials.textconv

      To restore Rails' decrypting diffs afterwards: bin/rails credentials:diff --enroll
    END
  end
end
