#!/bin/bash
set -e

# === CONFIGURATION ===
WEB_CONTAINER="webserver-tf"
DB_CONTAINER="dbserver-tf"
WP_URL="http://localhost:8080"
DB_ROOT_PASSWORD="0t4wf0j9"
DB_NAME="wordpress"
DB_USER="wp_user"

echo "=== WordPress Infrastructure Automated Tests ==="

# -------------------------------
# Test 1: WordPress Accessibility
# -------------------------------
echo "Test 1: Checking WordPress accessibility..."
HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" $WP_URL)
if [[ "$HTTP_CODE" -eq 200 || "$HTTP_CODE" -eq 302 ]]; then
    echo "✅ PASS: WordPress is accessible at $WP_URL"
else
    echo "❌ FAIL: WordPress returned HTTP $HTTP_CODE"
    exit 1
fi

# -------------------------------
# Test 2: Database Connectivity
# -------------------------------
echo "Test 2: Checking database connectivity..."
DB_OK=0
for i in {1..10}; do
  if docker run --rm --network container:$DB_CONTAINER mariadb:12.0.2 \
      mariadb -h127.0.0.1 -uroot -p"$DB_ROOT_PASSWORD" -e "SELECT 1;" &>/dev/null; then
    DB_OK=1
    echo "✅ PASS: Database is responding"
    break
  fi
  echo "Waiting for DB to start..."
  sleep 2
done

if [[ "$DB_OK" -ne 1 ]]; then
    echo "❌ FAIL: Database did not respond"
    exit 1
fi

# -------------------------------
# Test 3: Verify WordPress database exists
# -------------------------------
echo "Test 3: Verifying WordPress database exists..."
DB_EXISTS=$(docker run --rm --network container:$DB_CONTAINER mariadb:12.0.2 \
    mariadb -h127.0.0.1 -uroot -p"$DB_ROOT_PASSWORD" \
    -e "SHOW DATABASES LIKE '$DB_NAME';" | grep "$DB_NAME" || true)

if [[ "$DB_EXISTS" == "$DB_NAME" ]]; then
    echo "✅ PASS: Database '$DB_NAME' exists"
else
    echo "❌ FAIL: Database '$DB_NAME' does not exist"
    exit 1
fi

# -------------------------------
# Test 4: Container Network Connectivity
# -------------------------------
echo "Test 4: Checking container network connectivity..."
if docker exec $WEB_CONTAINER php -r 'if(@fsockopen("dbserver-tf",3306)){exit(0);}else{exit(1);}'; then
    echo "✅ PASS: Web container can communicate with DB container"
else
    echo "❌ FAIL: Network connectivity between containers failed"
    exit 1
fi

# -------------------------------
# Test 5: Verify containers are running
# -------------------------------
echo "Test 5: Checking container status..."
WEB_STATUS=$(docker inspect -f '{{.State.Running}}' $WEB_CONTAINER)
DB_STATUS=$(docker inspect -f '{{.State.Running}}' $DB_CONTAINER)
if [[ "$WEB_STATUS" == "true" && "$DB_STATUS" == "true" ]]; then
    echo "✅ PASS: All containers are running"
else
    echo "❌ FAIL: Some containers are not running"
    exit 1
fi

# -------------------------------
# Test 6: Verify WordPress files exist
# -------------------------------
echo "Test 6: Verifying WordPress files in web container..."
FILES_PRESENT=$(docker exec $WEB_CONTAINER ls /var/www/html | wc -l)
if [[ "$FILES_PRESENT" -gt 5 ]]; then
    echo "✅ PASS: WordPress files exist in /var/www/html"
else
    echo "❌ FAIL: WordPress files missing"
    exit 1
fi

echo -e "\n=== All Tests Passed Successfully ==="
exit 0

