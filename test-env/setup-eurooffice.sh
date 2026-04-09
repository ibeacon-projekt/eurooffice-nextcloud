#!/bin/bash
set -e

# Wait for Euro-Office Document Server to be ready
echo "Waiting for Euro-Office Document Server..."
until curl -sf http://eurooffice-docs/healthcheck > /dev/null 2>&1; do
    echo "  Waiting for http://eurooffice-docs/healthcheck..."
    sleep 5
done
echo "Document Server is ready!"

# Copy the eurooffice app into Nextcloud
echo "Copying Euro-Office app to Nextcloud..."
# Always copy from the mounted volume to ensure we have the latest version
if [ -d /eurooffice-nextcloud ]; then
    rm -rf /var/www/html/apps/eurooffice
    cp -r /eurooffice-nextcloud /var/www/html/apps/eurooffice
    echo "App copied!"
else
    echo "ERROR: App source not found at /eurooffice-nextcloud"
    exit 1
fi

# Set proper permissions
echo "Setting permissions..."
chown -R www-data:www-data /var/www/html/apps/eurooffice
chmod -R 755 /var/www/html/apps/eurooffice

# Install PHP dependencies if composer.json exists
if [ -f /var/www/html/apps/eurooffice/composer.json ]; then
    echo "Installing PHP dependencies..."
    cd /var/www/html/apps/eurooffice
    
    # Install composer if not present
    if ! command -v composer &> /dev/null; then
        echo "  Installing Composer..."
        curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
    fi
    
    composer install --no-dev --optimize-autoloader --no-interaction
    echo "Dependencies installed!"
fi

# Set trusted domains
php /var/www/html/occ config:system:set trusted_domains 1 --value="localhost"
php /var/www/html/occ config:system:set trusted_domains 2 --value="127.0.0.1"
php /var/www/html/occ config:system:set trusted_domains 3 --value="172.24.0.0/16"
php /var/www/html/occ config:system:set trusted_domains 4 --value="nextcloud"

# Enable the eurooffice app if not already enabled
if ! php /var/www/html/occ app:list | grep -q "eurooffice.*\(enabled\)"; then
    echo "Enabling Euro-Office app..."
    php /var/www/html/occ app:enable eurooffice
    echo "App enabled!"
else
    echo "Euro-Office app already enabled."
fi

# Configure integration settings
echo "Configuring integration settings..."
php /var/www/html/occ config:app:set eurooffice DocumentServerUrl --value="http://localhost:8082/"
php /var/www/html/occ config:app:set eurooffice DocumentServerInternalUrl --value="http://eurooffice-docs/"
php /var/www/html/occ config:app:set eurooffice StorageUrl --value="http://nextcloud/"
php /var/www/html/occ config:app:set eurooffice jwt_secret --value="mysecret"
php /var/www/html/occ config:app:set eurooffice VerifyPeerOff --value="true"
php /var/www/html/occ config:app:set eurooffice preview --value="true"

echo "Configuration complete!"
echo ""
echo "Verify with:"
echo "  docker compose exec nextcloud php occ eurooffice:documentserver --check"
