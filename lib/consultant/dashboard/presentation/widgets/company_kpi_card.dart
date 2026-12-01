import 'package:flutter/material.dart';
import 'package:tarazyar/core/constants/brand.dart';


class CompanyKpiCard extends StatelessWidget {

  const CompanyKpiCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
  });


  final String title;
  final String value;
  final IconData icon;



  @override
  Widget build(BuildContext context) {

    return Container(

      padding:
      const EdgeInsets.all(18),


      decoration:
      BoxDecoration(

        color:
        Colors.white,

        borderRadius:
        BorderRadius.circular(20),


        border:
        Border.all(
          color:
          Colors.grey.shade200,
        ),

      ),



      child: Row(

        children: [


          Container(

            width:
            52,

            height:
            52,


            decoration:
            BoxDecoration(

              color:
              Brand.navy
                  .withOpacity(.10),


              borderRadius:
              BorderRadius.circular(15),

            ),


            child:
            Icon(

              icon,

              color:
              Brand.navy,

            ),

          ),



          const SizedBox(
            width: 12,
          ),



          Expanded(

            child:
            Column(

              crossAxisAlignment:
              CrossAxisAlignment.start,


              children: [


                Text(

                  value,

                  style:
                  const TextStyle(

                    fontSize:
                    22,

                    fontWeight:
                    FontWeight.w900,

                  ),

                ),



                const SizedBox(
                  height: 4,
                ),



                Text(

                  title,

                  style:
                  TextStyle(

                    fontSize:
                    12,

                    color:
                    Colors.grey.shade600,

                  ),

                ),


              ],

            ),

          ),


        ],

      ),

    );

  }

}