# Aggiunta del font Playfair Display

Per aggiungere il font Playfair Display all'app:

1. Scarica il font da Google Fonts: https://fonts.google.com/specimen/Playfair+Display
2. Aggiungi i file TTF alla cartella del progetto Xcode (assicurati di selezionare "Copy items if needed" e di aggiungerli al target dell'app)
3. Nel file Info.plist, aggiungi la chiave "Fonts provided by application" (UIAppFonts) e includi i nomi dei file del font:
   - PlayfairDisplay-Bold.ttf
   - PlayfairDisplay-Regular.ttf
4. Pulisci e ricostruisci il progetto

Una volta completati questi passaggi, il font sarà disponibile per l'uso nell'app.
