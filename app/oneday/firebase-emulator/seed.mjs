import { demoAccounts, seedDemo } from './demo-data.mjs';
import { projectId } from './local-config.mjs';

await seedDemo();
console.log(projectId + ': added ' + Object.keys(demoAccounts).length + ' fictional accounts and job data.');
