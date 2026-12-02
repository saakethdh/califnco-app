
import { initializeApp } from "firebase/app";
import { getFirestore } from "firebase/firestore";
import { getAuth, signInAnonymously } from "firebase/auth";

const firebaseConfig = {
    apiKey: "AIzaSyCGpFEhN7DL7NK3p2X4ZufDp1d_BqukaNE",
    authDomain: "califnco-app-5b4a9.firebaseapp.com",
    projectId: "califnco-app-5b4a9",
    storageBucket: "califnco-app-5b4a9.firebasestorage.app",
    messagingSenderId: "806347632963",
    appId: "1:806347632963:web:9382603b610c774055fff6",
    measurementId: "G-YKBKJYYWYR"
};

const app = initializeApp(firebaseConfig);

export const db = getFirestore(app);
export const auth = getAuth(app);

export const authReady = signInAnonymously(auth).then((result) => {
    console.log("Califnco Admin UID:", result.user.uid);
    return result.user;
});
