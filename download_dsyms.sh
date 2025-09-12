#!/bin/bash

# Script per scaricare i dSYM mancanti per Google Mobile Ads e User Messaging Platform
# Questo script risolve i problemi di upload su App Store Connect

echo "🔍 Scaricamento dSYM per framework esterni..."

# Crea directory per dSYM se non esiste
mkdir -p "${BUILT_PRODUCTS_DIR}/${FRAMEWORKS_FOLDER_PATH}/"

# Google Mobile Ads dSYM
echo "📱 Scaricamento GoogleMobileAds dSYM..."
GOOGLE_ADS_DSYM_URL="https://dl.google.com/dl/cpdc/f8bfb8b3c736d39e/GoogleMobileAds-11.14.0.tar.gz"
TEMP_DIR=$(mktemp -d)

# Scarica e estrai Google Mobile Ads dSYM
curl -L "$GOOGLE_ADS_DSYM_URL" -o "$TEMP_DIR/GoogleMobileAds.tar.gz"
tar -xzf "$TEMP_DIR/GoogleMobileAds.tar.gz" -C "$TEMP_DIR"

# Trova e copia il dSYM
if [ -d "$TEMP_DIR/GoogleMobileAds-11.14.0" ]; then
    find "$TEMP_DIR/GoogleMobileAds-11.14.0" -name "*.dSYM" -exec cp -R {} "${BUILT_PRODUCTS_DIR}/" \;
    echo "✅ GoogleMobileAds dSYM copiato"
else
    echo "⚠️  GoogleMobileAds dSYM non trovato"
fi

# User Messaging Platform dSYM
echo "📨 Scaricamento UserMessagingPlatform dSYM..."
USER_MSG_DSYM_URL="https://dl.google.com/dl/cpdc/f8bfb8b3c736d39e/UserMessagingPlatform-2.7.0.tar.gz"

# Scarica e estrai User Messaging Platform dSYM
curl -L "$USER_MSG_DSYM_URL" -o "$TEMP_DIR/UserMessagingPlatform.tar.gz"
tar -xzf "$TEMP_DIR/UserMessagingPlatform.tar.gz" -C "$TEMP_DIR"

# Trova e copia il dSYM
if [ -d "$TEMP_DIR/UserMessagingPlatform-2.7.0" ]; then
    find "$TEMP_DIR/UserMessagingPlatform-2.7.0" -name "*.dSYM" -exec cp -R {} "${BUILT_PRODUCTS_DIR}/" \;
    echo "✅ UserMessagingPlatform dSYM copiato"
else
    echo "⚠️  UserMessagingPlatform dSYM non trovato"
fi

# Pulizia
rm -rf "$TEMP_DIR"

echo "🎉 Download dSYM completato!"
