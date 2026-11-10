#while true; do echo -n "Sophia é linda! " ; done
echo "Você acha que a Sophia é linda? (s/n)?"
read a
if [ "$a" = "s" ] ; then 
  echo "Você é uma pessoa de bom gosto"
else 
  echo "Você não sabe de nada"
fi
