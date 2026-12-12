const fs=require('fs');
const p='djassa-backend-github/server.js';
const lines=fs.readFileSync(p,'utf8').split(/\r?\n/);
const idx=7125;
lines[idx]="    try { createNotification(all[idx].sellerId, 'livraison_picked_up', 'Colis r?cup?r?', 'Le colis a ?t? r?cup?r? par le livreur.', { livraisonId: all[idx].id }, 'livraison_pickup:' + all[idx].id); } catch (e) {}";
fs.writeFileSync(p, lines.join('\n'),'utf8');
console.log('done');
