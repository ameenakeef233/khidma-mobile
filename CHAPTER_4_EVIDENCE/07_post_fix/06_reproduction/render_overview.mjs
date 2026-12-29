import {instance} from '/private/tmp/khidma-chapter4/render/node_modules/@viz-js/viz/dist/viz.js';
import sharp from '/Users/macbook/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/sharp/dist/index.mjs';import fs from 'node:fs';
const path='/Users/macbook/Developer/fyptest/CHAPTER_4_EVIDENCE/07_post_fix/04_diagrams/Figure_4_39_ERD';const v=await instance();const svg=v.renderString(fs.readFileSync(path+'.dot','utf8'),{format:'svg'});fs.writeFileSync(path+'.svg',svg);await sharp(Buffer.from(svg),{density:140}).resize({width:3000}).png().toFile(path+'.png');
