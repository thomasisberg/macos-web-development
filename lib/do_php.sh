#!/bin/bash

# ----------------------------------------------------------
# PHP
# ----------------------------------------------------------

do_php ()
{
    # Prepare custom log directory.
    echo -e "${C_1}Preparing PHP log directory ...${C_0}"
    if ! $DRY_RUN; then
        sudo mkdir -p $PHP_LOG_DIR
        sudo chgrp -R staff $PHP_LOG_DIR
        sudo chmod -R ug+w $PHP_LOG_DIR
    fi

    # Install PHP ini file.
    if ! [ -f "$PHP_INI_DEST" ]; then
        echo -e "${C_1}Installing PHP ini ...${C_0}"
        if ! $DRY_RUN; then
            sudo mkdir -p $PHP_INI_DIR
            sudo cp "$DIR/php.ini" $PHP_INI_DEST
        fi
    else
        echo -e "${C_2}PHP ini already installed. Will not overwrite.${C_0}"
    fi

    local SHOULD_ENABLE_DEPRECATED_PHP=true

    # Install PHP versions.
    for php_version in ${PHP_VERSIONS[*]}; do

        # Check if PHP version is deprectated in Homebrew, or is not yet
        # available from Homebrew core and must come from shivammathur/php.
        local IS_DEPRECATED_PHP=false
        if printf "%s\n" "${DEPRECATED_PHP_VERSIONS[@]}" | grep -Fxq "$php_version"; then
            IS_DEPRECATED_PHP=true
        fi
        local USES_SHIVAMMATHUR_TAP=$IS_DEPRECATED_PHP
        if printf "%s\n" "${SHIVAMMATHUR_TAP_PHP_VERSIONS[@]}" | grep -Fxq "$php_version"; then
            USES_SHIVAMMATHUR_TAP=true
        fi

        # Enable Homebrew PHP packages from shivammathur/php, when needed.
        if [[ $USES_SHIVAMMATHUR_TAP == true && $SHOULD_ENABLE_DEPRECATED_PHP == true ]]; then
            if ! $HAS_BREW; then
                echo -e "${C_1}Would enable Homebrew PHP packages from shivammathur/php if Homebrew was actually installed.${C_0}"
            else
                echo -e "${C_1}Enable Homebrew PHP packages from shivammathur/php ...${C_0}"
                if ! $DRY_RUN; then
                    SHOULD_ENABLE_DEPRECATED_PHP=false
                    brew tap shivammathur/php
                fi
                echo -e "${C_1}Homebrew PHP packages from shivammathur/php enabled.${C_0}"
            fi
        fi

        local PHP_PACKAGE="php@$php_version"
        if $USES_SHIVAMMATHUR_TAP; then
            PHP_PACKAGE="shivammathur/php/php@$php_version"
        fi

        if ! $HAS_BREW; then
            echo -e "${C_1}Would install php$php_version if Homebrew was actually installed.${C_0}"
        else
            # Resolve the real Homebrew formula name. The newest PHP release is
            # shipped as the unversioned `php` formula; `php@X.Y` is only an alias
            # to it until a newer release becomes the latest. `brew info` reports
            # the canonical formula name on its first line.
            local CANONICAL_PACKAGE
            CANONICAL_PACKAGE="$(brew info "$PHP_PACKAGE" 2>/dev/null | sed -n '1s/^==> \([^:]*\):.*/\1/p')"
            if [ -n "$CANONICAL_PACKAGE" ]; then
                PHP_PACKAGE="$CANONICAL_PACKAGE"
            fi

            # Is the requested major.minor version actually installed for that
            # formula? (Plain `php` may be installed but at an older version.)
            local INSTALLED_VERSIONS
            INSTALLED_VERSIONS="$(brew ls --versions "$PHP_PACKAGE" 2>/dev/null || true)"
            if echo "$INSTALLED_VERSIONS" | grep -qE "(^| )$php_version\."; then
                echo -e "${C_2}php$php_version already installed.${C_0}"
            elif [ -n "$INSTALLED_VERSIONS" ]; then
                # Formula present but at a different version – happens when the
                # latest PHP is the unversioned `php` formula and it is outdated.
                echo -e "${C_1}Upgrading $PHP_PACKAGE to php$php_version ...${C_0}"
                if ! $DRY_RUN; then
                    brew upgrade "$PHP_PACKAGE"
                fi
            else
                echo -e "${C_1}Installing php$php_version ($PHP_PACKAGE) ...${C_0}"
                if ! $DRY_RUN; then
                    brew install "$PHP_PACKAGE"
                fi
            fi
        fi

        # PHP ini.
        PHP_VERSION_INI_DIR="$HOMEBREW_PATH/etc/php/$php_version/conf.d"
        PHP_VERSION_INI_PATH="$PHP_VERSION_INI_DIR/macos-web-development.ini"
        if ! [ -f "$PHP_VERSION_INI_PATH" ]; then
            echo -e "${C_1}Installing PHP ini for php$php_version ...${C_0}"
            if ! $DRY_RUN; then
                if ! [ -d "$PHP_VERSION_INI_DIR" ]; then
                    mkdir -p "$PHP_VERSION_INI_DIR"
                fi
                ln -s $PHP_INI_DEST "$PHP_VERSION_INI_PATH"
            fi
        else
            echo -e "${C_2}PHP ini for php$php_version already installed. Will not overwrite.${C_0}"
        fi
    done

    # Apache PHP config.
    echo -e "${C_1}Installing Apache PHP config ...${C_0}"
    APACHE_PHP_INJECT='<IfModule dir_module>\n    DirectoryIndex index.php index.html\n</IfModule>\n<FilesMatch \.php\$>\n    SetHandler application/x-httpd-php\n</FilesMatch>'
    if $APACHE_PATH_CONF_EXISTS; then
        if ! $DRY_RUN; then
            sudo perl -i -0pe "s|^<IfModule dir_module>\n.*DirectoryIndex index.html\n</IfModule>|$APACHE_PHP_INJECT|mg" $APACHE_PATH_CONF
            echo -e "${C_1}Restarting Apache ...${C_0}"
            brew services restart httpd
        # else
            # Disabled until I figure out how to print changed lines only with perl.
            # sudo perl -0pe "s|^<IfModule dir_module>\n.*DirectoryIndex index.html\n</IfModule>|$APACHE_PHP_INJECT|mg" $APACHE_PATH_CONF
        fi
    else
        if ! $DRY_RUN; then
            echo -e "${C_INFO}Apache configuration file was not found at $APACHE_PATH_CONF. PHP configuration not installed. Wanted to inject:\n${C_0}$APACHE_PHP_INJECT"
        fi
    fi

    # PHP info page.
    if $INSTALL_APACHE; then
        if ! [ -f "$APACHE_DOC_ROOT/info.php" ]; then
            echo -e "${C_1}Installing ${C_INFO}http://$APACHE_SERVER_NAME/info.php${C_0}"
            if ! $DRY_RUN; then
                echo "<?php phpinfo();" > "$APACHE_DOC_ROOT/info.php"
            fi
        else
            echo -e "${C_INFO}http://$APACHE_SERVER_NAME/info.php${C_2} already installed. Will not overwrite.${C_0}"
        fi
    fi

    # Install sphp script.
    # if ! [ -x "$(command -v sphp)" ]; then
        echo -e "${C_1}Installing sphp ...${C_0}"
        if ! $DRY_RUN; then
            cp "$DIR/sphp.sh" /usr/local/bin/sphp
            chmod +x /usr/local/bin/sphp
            echo -e "${C_EM}Switch PHP version using for example ${C_0}sphp $PHP_EXAMPLE_VERSION"
        fi
    # else
    #     echo -e "${C_2}sphp already installed.${C_0}"
    # fi
}
